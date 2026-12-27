# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::AuthZen do
  include_context 'with a stub server'

  let(:auth_zen) { permit.auth_zen }
  let(:jane) { { type: 'user', id: 'jane' } }
  let(:report) { { type: 'document', id: 'report-7', tenant: 'acme' } }
  let(:question) { { subject: jane, action: 'read', resource: report } }
  let(:sent_question) do
    { 'subject' => { 'type' => 'user', 'id' => 'jane' }, 'action' => { 'name' => 'read' },
      'resource' => { 'type' => 'document', 'id' => 'report-7',
                      'properties' => { 'tenant' => 'acme' } } }
  end

  describe '#evaluation' do
    it 'takes keywords, a Hash or an object' do
      server.always { [200, { decision: true }] }

      expect([auth_zen.evaluation(**question), auth_zen.evaluation(question),
              auth_zen.evaluation(Permit::AuthZenEvaluation.new(**question))]).to all(be_allowed)
      expect(asked).to eq(['POST /access/v1/evaluation'] * 3)
      expect(server.requests.map { |request| JSON.parse(request.body) }).to all(eq(sent_question))
    end

    it 'sends properties and the context, merged with that of the client' do
      server.reply(200, { decision: false })
      client(context: { app: 'web' }).auth_zen.evaluation(
        subject: { **jane, properties: { level: 4 } }, action: 'read',
        resource: { **report, properties: { secret: true } }, context: { ip: '::1' }
      )

      expect(sent['subject']['properties']).to eq('level' => 4)
      expect(sent['resource']['properties']).to eq('tenant' => 'acme', 'secret' => true)
      expect(sent['context']).to eq('app' => 'web', 'ip' => '::1')
    end

    it 'sends no tenant that the question does not name, and no header for it' do
      server.reply(200, { decision: false })
      auth_zen.evaluation(subject: { **jane, properties: {} }, action: 'read',
                          resource: { type: 'document', properties: {} })

      expect(sent).to eq('subject' => { 'type' => 'user', 'id' => 'jane' },
                         'action' => { 'name' => 'read' }, 'resource' => { 'type' => 'document' })
      expect(server.requests.last.headers).not_to include('x-tenant-id')
    end

    it 'refuses a question in two forms, and a name that is no field' do
      expect { auth_zen.evaluation(question, action: 'edit') }.to raise_error(
        ArgumentError, 'Give evaluation as one Hash or as keywords, not both: action.'
      )
      expect { auth_zen.evaluation(**question, tenant: 'acme') }
        .to raise_error(ArgumentError, /no field "tenant"/)
      expect(server.requests).to be_empty
    end
  end

  describe '#evaluations' do
    it 'asks all questions with one request' do
      server.reply(200, { evaluations: [{ decision: true }, { decision: false }] })
      decisions = auth_zen.evaluations([question, { **question, context: { ip: '::1' } }])

      expect(decisions).to all(be_a(Permit::AuthZenDecision)).and be_frozen
      expect(decisions.map(&:allowed?)).to eq([true, false])
      expect(asked).to eq(['POST /access/v1/evaluations'])
      expect(sent).to eq('evaluations' => [sent_question,
                                           sent_question.merge('context' => { 'ip' => '::1' })])
    end

    it 'sends nothing without questions, but needs an open client' do
      expect(auth_zen.evaluations([])).to eq([]).and be_frozen
      expect(server.requests).to be_empty

      permit.close
      expect { auth_zen.evaluations([]) }.to raise_error(Permit::StateError)
    end

    it 'names the question that is wrong' do
      expect { auth_zen.evaluations([question, { subject: jane, action: 'read' }]) }
        .to raise_error(ArgumentError, 'evaluations[1]: missing keyword: :resource')
      expect { auth_zen.evaluations(question) }
        .to raise_error(ArgumentError, 'evaluations is a Hash. Use an Array.')
    end

    it 'says how many decisions came for another number of questions' do
      server.reply(200, { evaluations: [{ decision: true }] })

      expect { auth_zen.evaluations([question, question]) }.to raise_error(
        Permit::UnexpectedResponseError, /: the reply has 1 decisions for 2 questions\.\z/
      )
    end
  end

  describe '#metadata' do
    it 'returns the addresses' do
      server.reply(200, reply_for('authZen.metadata/all'))

      expect(auth_zen.metadata).to be_a(Permit::Models::AuthZenMetadata)
      expect(asked).to eq(['GET /.well-known/authzen-configuration'])
    end
  end

  describe '#search_subjects' do
    it 'returns subjects' do
      server.reply(200, { results: [{ type: 'user', id: 'jane' }], page: { next_token: '' } })

      expect(auth_zen.search_subjects('user', 'read', report))
        .to eq([Permit::AuthZenSubject.new(**jane)]).and be_frozen
      expect(asked).to eq(['POST /access/v1/search/subject'])
      expect(sent).to eq('subject' => { 'type' => 'user' }, 'action' => { 'name' => 'read' },
                         'resource' => sent_question['resource'])
    end
  end

  describe '#search_resources' do
    it 'returns objects without a tenant, which can get one for an evaluation' do
      server.reply(200, { results: [{ type: 'document', id: 'report-7',
                                      properties: { tenant: 'b', secret: true } }] })
      server.reply(200, { decision: true })
      found = auth_zen.search_resources(jane, 'read', 'document', context: { a: 1 }).first
      expect(sent).to eq('subject' => sent_question['subject'], 'action' => { 'name' => 'read' },
                         'resource' => { 'type' => 'document' }, 'context' => { 'a' => 1 })

      auth_zen.evaluation(subject: jane, action: 'read', resource: found.with(tenant: 'acme'))
      expect(sent['resource']['properties']).to eq('tenant' => 'acme', 'secret' => true)
      expect(asked.first).to eq('POST /access/v1/search/resource')
    end
  end

  describe '#search_actions' do
    it 'returns names' do
      server.reply(200, { results: [{ name: 'document:read' }, { name: 'document:edit' }] })

      expect(auth_zen.search_actions(jane, { type: 'document' }))
        .to eq(%w[document:read document:edit]).and be_frozen
      expect(asked).to eq(['POST /access/v1/search/action'])
      expect(sent)
        .to eq('subject' => sent_question['subject'], 'resource' => { 'type' => 'document' })
    end
  end

  describe 'the pages of a search' do
    def page(*names, token: nil)
      { results: names.map { |name| { name: name } }, page: { next_token: token } }
    end

    it 'are read until there is no next one' do
      server.reply(200, page('a', token: 'one'))
      server.reply(200, page('b', token: 'two'))
      server.reply(200, page('c'))

      expect(auth_zen.search_actions(jane, report, context: { a: 1 })).to eq(%w[a b c])
      bodies = server.requests.map { |request| JSON.parse(request.body) }
      expect(bodies.map { |body| body.delete('page') })
        .to eq([nil, { 'next_token' => 'one' }, { 'next_token' => 'two' }])
      expect(bodies.uniq.size).to eq(1)
    end

    it 'raise if a page has the name of an earlier one' do
      server.reply(200, page('a', token: 'one'))
      server.reply(200, page('b', token: 'two'))
      server.reply(200, page('c', token: 'one'))

      expect { auth_zen.search_actions(jane, report) }.to raise_error(
        Permit::UnexpectedResponseError, /the reply names a next page that it named before/
      )
    end

    it 'end with the client, as a call that was running' do
      server.answer do |socket|
        permit.close
        socket.write(StubServer.http(200, page('a', token: 'one')))
      end

      expect { auth_zen.search_actions(jane, report) }.to raise_error(
        Permit::ConnectionError, 'authzen_search_actions: the client was closed during the call.'
      )
      expect { auth_zen.search_actions(jane, report) }.to raise_error(Permit::StateError)
    end

    it 'have the time limit of one call together' do
      slow_replies(14.5, [200, page('a', token: 'one')], [200, page('b', token: 'two')])
      server.stall(5) # The last page has the second that is left.

      expect { permit.with_timeout(30).auth_zen.search_actions(jane, report) }
        .to raise_error(Permit::TimeoutError)
      expect(server.requests.size).to eq(3)
    end
  end

  {
    'subject_type is blank. It needs a value.' =>
      ->(z, _) { z.search_subjects(' ', 'read', { type: 'document' }) },
    'action is blank. It needs a value.' =>
      ->(z, _) { z.search_subjects('user', '', { type: 'document' }) },
    'resource is a String. Use a Hash or a Permit::AuthZenResource.' => lambda { |z, _|
      z.search_subjects('user', 'read', 'document')
    },
    'resource_type holds a colon.' => ->(z, jane) { z.search_resources(jane, 'read', 'a:b') },
    'resource_type is blank. It needs a value.' =>
      ->(z, jane) { z.search_resources(jane, 'read', '') },
    'subject is a String. Use a Hash or a Permit::AuthZenSubject.' => lambda { |z, _|
      z.search_actions('jane', { type: 'document' })
    },
    'context is nil. Use a Hash.' => lambda { |z, jane|
      z.search_actions(jane, { type: 'document' }, context: nil)
    }
  }.each do |message, call|
    it "says: #{message}" do
      expect { call.call(auth_zen, jane) }.to raise_error(ArgumentError, message)
      expect(server.requests).to be_empty
    end
  end
end
