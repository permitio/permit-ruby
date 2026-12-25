# frozen_string_literal: true

require 'support/decision_calls'
require 'support/error_helpers'
require 'support/service_helpers'

# Checks each row of docs/decisions.md.
RSpec.describe 'Permit::Internal::Decisions' do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:permit) { client(max_retries: 0) }
  let(:check) { DecisionCalls::CHECK }
  let(:question) { DecisionCalls::QUESTION }

  # Expects that a call raises for this reply. The block makes the call, or `name` names it.
  def expect_refused(body, name = nil, &call)
    call ||= DecisionCalls::ALL.fetch(name).last
    server.reply(200, body)
    expect(error_of { call.call(permit) })
      .to be_an_instance_of(Permit::UnexpectedResponseError).and have_attributes(status: 200)
  end

  # What a program of the caller does after `if`. An error is no answer.
  def allowed?(body)
    server.reply(200, body)
    yield(permit) ? :allowed : :denied
  rescue Permit::UnexpectedResponseError
    :raised
  end

  describe 'check and check_url' do
    {
      '{"allow":true}' => true,
      '{"allow":false}' => false,
      '{"allow":true,"result":false,"debug":{"a":[]}}' => true,
      '{"allow":false,"result":true,"query":{"allow":true}}' => false,
      '{"result":true,"allow":false}' => false,
      '{"allow":true,"debug":null}' => true,
      '{"score":1.5E3,"allow":true,"n":-2E-1}' => true
    }.each do |body, decision|
      it "return #{decision} for #{body}" do
        2.times { server.reply(200, body) }

        expect(permit.check('jane', 'read', 'document')).to be(decision)
        expect(permit.check_url('jane', 'GET', DecisionCalls::URL, tenant: 'acme')).to be(decision)
      end
    end
  end

  describe 'a reply that is no decision' do
    [
      '{}', '{"allow":null}', '{"allow":"true"}', '{"allow":"false"}', '{"allow":1}', '{"allow":0}',
      '{"allow":{"allow":true}}', '{"allow":[true]}', '{"result":true}',
      '{"result":{"allow":true}}', '{"Allow":true}', '{"ALLOW":false}', '{"allow ":true}',
      '{"allowed":true}', '{"allow":false,"allow":true}', '{"allow":true,"allow":true}',
      '{"allow":false,"\u0061llow":true}', '{"allow":TRUE}', '{"allow":truE}', '{"allow":yes}',
      '{"allow":truefalse}', '{"allow"=true}', '{"allow":true,}', '{,"allow":true}',
      '{"allow":true;"a":1}', '{"allow":true "a":1}', "{'allow':true}", '{allow:true}',
      '{"debug":{"a":1,},"allow":true}', '{"allow":true,"text":"\u12G4"}',
      '{"allow":true,"text":"\x"}', '[{"allow":true}]', 'true', 'false', '"true"'
    ].each do |body|
      it "raises in every check for #{body}" do
        expect_refused(body, 'check')
        expect_refused(body, 'check_url')
        expect_refused(%({"allow":[#{body}]}), 'bulk_check')
        expect_refused(%({"allow":[#{body}]}), 'filter_objects')
      end
    end
  end

  describe 'bulk_check' do
    it 'returns the decisions in the order of the checks' do
      server.reply(200, '{"allow":[{"allow":true,"result":false},{"allow":false},{"allow":true}]}')

      expect(permit.bulk_check([check] * 3)).to eq([true, false, true]).and be_frozen
    end

    [
      '{"allow":[]}', '{"allow":[{"allow":true}]}',
      '{"allow":[{"allow":true},{"allow":true},{"allow":true}]}', '{"allow":[{"allow":true},null]}',
      '{"allow":[{"allow":true},{}]}', '{"allow":[true,true]}',
      '{"allow":[{"allow":true},{"allow":true},]}', '{"allow":[{"allow":true},,{"allow":true}]}',
      '{"allow":true}', '{"allow":null}', '{"allow":{"0":{"allow":true},"1":{"allow":true}}}',
      '{"result":[{"allow":true},{"allow":true}]}', '[{"allow":true},{"allow":true}]', '{}'
    ].each do |body|
      it "raises for two checks and #{body}" do
        expect_refused(body) { |p| p.bulk_check([check, check]) }
        expect_refused(body) { |p| p.filter_objects('jane', 'read', %w[document:a document:b]) }
      end
    end

    it 'says how many decisions came, and where to look' do
      server.reply(200, '{"allow":[{"allow":true}]}')
      server.reply(200, '{"allow":[]}')
      hint = 'the reply has %d decisions for 2 checks. If you run the PDP yourself, check its ' \
             'version and its logs.'

      expect(error_of { permit.bulk_check([check, check]) }.message).to end_with(format(hint, 1))
      expect(error_of { permit.bulk_check([check, check]) }.message)
        .to end_with("#{format(hint, 0)} A container older than 0.9.0 gives none until its " \
                     'policy is loaded.')
    end
  end

  describe 'check_in_all_tenants' do
    it 'returns the tenants that allow, in the order of the reply' do
      server.reply(200, <<~JSON)
        {"allowed_tenants":[
          {"allow":true,"tenant":{"key":"b","attributes":{"tier":1}},"result":false},
          {"allow":false,"tenant":{"key":"denied","attributes":{}},"result":true},
          {"allow":true,"tenant":{"key":"a","attributes":null}}]}
      JSON
      tenants = permit.check_in_all_tenants('jane', 'read', 'document')

      expect(tenants).to be_frozen
      expect(tenants.map(&:key)).to eq(%w[b a])
      expect(tenants.map(&:attributes)).to eq([{ 'tier' => 1 }, {}])
    end

    [
      '{}', '[]', '{"allowed_tenants":null}', '{"allowed_tenants":{}}', '{"allow":true}',
      '{"allowed_tenants":[null]}', '{"allowed_tenants":[{"tenant":{"key":"a"}}]}',
      '{"allowed_tenants":[{"allow":null,"tenant":{"key":"a"}}]}',
      '{"allowed_tenants":[{"allow":"true","tenant":{"key":"a"}}]}',
      '{"allowed_tenants":[{"allow":true}]}', '{"allowed_tenants":[{"allow":true,"tenant":null}]}',
      '{"allowed_tenants":[{"allow":true,"tenant":"a"}]}',
      '{"allowed_tenants":[{"allow":true,"tenant":{}}]}', '{"allowed_tenants":[{"allow":false}]}',
      '{"allowed_tenants":[{"allow":false,"tenant":{}}]}', '{"allowed_tenants":[{"key":"a"}]}'
    ].each do |body|
      it("raises for #{body}") { expect_refused(body, 'check_in_all_tenants') }
    end
  end

  describe 'get_user_tenants' do
    it 'returns the tenants in the order of the reply' do
      server.reply(200, '[{"key":"b","attributes":{"n":null}},{"key":"a"}]')
      tenants = permit.get_user_tenants('jane')

      expect(tenants.map(&:key)).to eq(%w[b a])
      expect(tenants.map(&:attributes)).to eq([{ 'n' => nil }, {}])
    end

    [
      '{}', '{"tenants":[]}', '[null]', '["a"]', '[{}]', '[{"key":1}]',
      '[{"key":null,"attributes":{}}]', '[{"key":"a","key":"b"}]', '[{"key":"a","attributes":[]}]'
    ].each do |body|
      it("raises for #{body}") { expect_refused(body, 'get_user_tenants') }
    end
  end

  describe 'get_user_permissions' do
    it 'returns the permissions by object' do
      server.reply(200, <<~JSON)
        {"__tenant:acme":{"tenant":{"key":"acme","attributes":{}},
           "permissions":["document:read"],"roles":["viewer"]},
         "document:a":{"tenant":{"key":"acme"},"permissions":[],
           "resource":{"type":"document","key":"a","attributes":{"x":1}}}}
      JSON
      found = permit.get_user_permissions('jane')

      expect(found.keys).to eq(['__tenant:acme', 'document:a'])
      expect(found['__tenant:acme']).to have_attributes(permissions: ['document:read'],
                                                        roles: ['viewer'], resource: nil)
      expect(found['document:a'].resource)
        .to have_attributes(type: 'document', key: 'a', attributes: { 'x' => 1 })
    end

    [
      '[]', '{"a":null}', '{"a":[]}', '{"a":{}}', '{"a":{"permissions":null}}',
      '{"a":{"permissions":"document:read"}}', '{"a":{"permissions":[1]}}',
      '{"a":{"permissions":[null]}}', '{"a":{"permissions":[]},"a":{"permissions":["b"]}}',
      '{"a":{"permissions":[],"roles":"admin"}}', '{"a":{"permissions":[],"tenant":{}}}'
    ].each do |body|
      it("raises for #{body}") { expect_refused(body, 'get_user_permissions') }
    end
  end

  describe 'get_authorized_users' do
    it 'returns the users who have an assignment' do
      server.reply(200, <<~JSON)
        {"resource":"document:a","tenant":"acme","users":{"joe":[],
          "jane":[{"user":"jane","tenant":"acme","resource":"document:a","role":"viewer"}]}}
      JSON
      found = permit.get_authorized_users('read', 'document:a')

      expect(found).to have_attributes(resource: 'document:a', tenant: 'acme')
      expect(found.users.keys).to eq(['jane'])
      expect(found.users['jane'].first).to have_attributes(role: 'viewer', tenant: 'acme')
    end

    [
      '[]', '{}', '{"resource":"a","tenant":"b"}', '{"resource":"a","users":{}}',
      '{"tenant":"b","users":{}}', '{"resource":"a","tenant":"b","users":[]}',
      '{"resource":"a","tenant":"b","users":{"jane":null}}',
      '{"resource":"a","tenant":"b","users":{"jane":[{"user":"jane"}]}}',
      '{"resource":"a","tenant":"b","users":{"jane":[],"jane":[]}}'
    ].each do |body|
      it("raises for #{body}") { expect_refused(body, 'get_authorized_users') }
    end
  end

  describe 'an AuthZEN decision' do
    it 'is an object that answers allowed?' do
      server.reply(200, '{"decision":true,"context":{"reason":"a role"},"allow":false}')
      server.reply(200, '{"decision":false}')

      expect(permit.auth_zen.evaluation(question))
        .to have_attributes(allowed?: true, context: { 'reason' => 'a role' })
      expect(permit.auth_zen.evaluation(question)).to have_attributes(allowed?: false, context: {})
    end

    it 'comes back for each question, in the same order' do
      server.reply(200, '{"evaluations":[{"decision":true},{"decision":false}]}')

      expect(permit.auth_zen.evaluations([question, question]).map(&:allowed?)).to eq([true, false])
    end

    [
      '{}', '{"decision":null}', '{"decision":"true"}', '{"decision":1}', '{"allow":true}',
      '{"Decision":true}', '{"decision":[true]}', '{"decision":false,"decision":true}',
      '{"decision":true,"context":[]}', '[]', 'true'
    ].each do |body|
      it "is nothing for #{body}" do
        expect_refused(body, 'auth_zen.evaluation')
        expect_refused(%({"evaluations":[#{body}]}), 'auth_zen.evaluations')
      end
    end

    [
      '{}', '[]', '{"evaluations":null}', '{"evaluations":{}}', '{"evaluations":[]}',
      '{"evaluations":[{"decision":true}]}', '{"evaluations":[{"decision":true},null]}',
      '{"evaluations":[{"decision":true},{"decision":true},{"decision":true}]}'
    ].each do |body|
      it "is nothing for two questions and #{body}" do
        expect_refused(body) { |p| p.auth_zen.evaluations([question, question]) }
      end
    end
  end

  describe 'a search of AuthZEN' do
    malformed = ['{}', '[]', '{"results":null}', '{"results":{}}', '{"results":[],"page":[]}',
                 '{"results":[],"page":{"next_token":7}}']

    {
      'auth_zen.search_subjects' => [
        '{"type":"user"}', '{"id":"jane"}', '{"type":"user","id":7}', '{"type":"user","id":""}',
        '{"type":" ","id":"jane"}', '"jane"', 'null'
      ],
      'auth_zen.search_resources' => [
        '{"type":"document"}', '{"type":"document","id":null}', '{"id":"a"}',
        '{"type":"document","id":" "}', '{"type":"","id":"a"}', '{"type":"document:a","id":"a"}',
        '"a"', 'null'
      ],
      'auth_zen.search_actions' => ['{}', '{"name":null}', '{"name":7}', '"document:read"', 'null']
    }.each do |name, results|
      results.each do |result|
        it "raises in #{name} for the result #{result}" do
          expect_refused(%({"results":[#{result}]}), name)
        end
      end

      malformed.each do |body|
        it("raises in #{name} for #{body}") { expect_refused(body, name) }
      end
    end
  end

  describe 'every call' do
    failures = {
      302 => Permit::UnexpectedResponseError, 400 => Permit::ApiError,
      401 => Permit::UnauthorizedError, 403 => Permit::ForbiddenError,
      404 => Permit::NotFoundError, 409 => Permit::ConflictError, 418 => Permit::ApiError,
      422 => Permit::ValidationError, 429 => Permit::RateLimitedError,
      500 => Permit::ServerError, 503 => Permit::ServerError
    }

    DecisionCalls::ALL.each do |name, (reply, call)|
      it "of #{name} raises for a body that is no JSON, and for one that is cut" do
        ['', ' ', 'null', '<html>ok</html>', reply.chop, "#{reply}x", "#{reply}#{reply}",
         "\u{FEFF}#{reply}"].each { |body| expect_refused(body, name) }
      end

      failures.each do |status, error|
        it "of #{name} raises #{error} for status #{status}, whatever the body says" do
          server.reply(status, reply)

          expect(error_of { call.call(permit) }).to be_an_instance_of(error)
        end
      end

      it "of #{name} raises if there is no reply in time" do
        server.drop
        expect(error_of { call.call(permit) }).to be_an_instance_of(Permit::ConnectionError)

        server.stall(1)
        expect(error_of { call.call(permit.with_timeout(0.1)) })
          .to be_an_instance_of(Permit::TimeoutError)
      end

      it "of #{name} is sent again after an error of the PDP" do
        server.reply(429)
        server.reply(503)
        server.drop
        server.reply(200, reply)

        expect { call.call(client(max_retries: 3, max_backoff: 0)) }.not_to raise_error
      end
    end
  end

  describe 'an error status' do
    let(:permit) { client(max_retries: 3, max_backoff: 0) }
    let(:only) { 'Only the PDP container serves this call. The cloud PDP does not.' }

    it 'ends the call at once if another attempt would not change it' do
      statuses = [302, 400, 401, 403, 404, 405, 409, 422, 501, 505]
      statuses.each do |status|
        server.reply(status, '{"allow":true}')
        expect { permit.check('jane', 'read', 'document') }.to raise_error(Permit::Error)
      end

      expect(server.requests.size).to eq(statuses.size)
    end

    {
      'check_in_all_tenants' => ->(p) { p.check_in_all_tenants('jane', 'read', 'document') },
      'check_url' => ->(p) { p.check_url('jane', 'GET', DecisionCalls::URL, tenant: 'acme') },
      'get_local_role_assignments' => lambda(&:get_local_role_assignments)
    }.each do |name, call|
      it "tells for #{name} that only the container serves it" do
        statuses = [404, 405, 501]
        statuses.each do |status|
          server.reply(status)
          expect(error_of { call.call(permit) }.message).to include(only)
        end

        server.reply(404, { message: 'There is no such object.' })
        expect(error_of { call.call(permit) }.message).not_to include(only)
      end
    end

    it 'names the call to use on the cloud PDP in place of check_in_all_tenants' do
      server.reply(404)

      expect(error_of { permit.check_in_all_tenants('jane', 'read', 'document') }.message)
        .to include('get_user_permissions')
    end
  end

  describe 'if with an AuthZEN decision' do
    it 'has to ask allowed?, because in Ruby an object is always true' do
      denied = '{"decision":false}'

      expect(allowed?(denied) { |p| p.auth_zen.evaluation(question).allowed? }).to eq(:denied)
      expect(allowed?(denied) { |p| p.auth_zen.evaluation(question) }).to eq(:allowed)
    end

    it 'has to ask allowed? of each one after evaluations' do
      denied = '{"evaluations":[{"decision":false}]}'

      expect(allowed?(denied) { |p| p.auth_zen.evaluations([question]).all?(&:allowed?) })
        .to eq(:denied)
      expect(allowed?(denied) { |p| p.auth_zen.evaluations([question]).all? }).to eq(:allowed)
    end
  end
end
