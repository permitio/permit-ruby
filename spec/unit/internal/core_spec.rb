# frozen_string_literal: true

require 'logger'
require 'stringio'
require 'support/service_helpers'

RSpec.describe 'Permit::Internal::Core' do
  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }

  # How many seconds the block takes.
  def seconds
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end

  describe 'a warning at the start' do
    let(:output) { StringIO.new }
    let(:logger) { Logger.new(output, formatter: ->(level, _, _, text) { "#{level} #{text}\n" }) }

    it 'is about an API key that is sent without encryption' do
      client(api_url: 'http://api.example:81/base', logger: logger)

      expect(output.string).to eq('WARN The API URL http://api.example:81 uses http, so the API ' \
                                  "key is sent without encryption.\n")
    end

    it 'is about facts that go to the cloud PDP' do
      client(pdp_url: 'https://cloudpdp.api.permit.io', facts_via_pdp: true, logger: logger)

      expect(output.string).to eq('WARN Facts go through the PDP, and the cloud PDP does not ' \
                                  "serve them. Use the URL of a PDP container.\n")
    end

    it 'is not written if everything is right' do
      client(logger: logger)
      client(pdp_url: 'https://cloudpdp.api.permit.io', logger: logger)
      client(pdp_url: 'http://pdp:7000', facts_via_pdp: true, logger: logger)

      expect(output.string).to be_empty
    end
  end

  describe 'a view' do
    it 'has another scope, on the same connections' do
      3.times { server.reply(200, jane) }
      permit.users.get('jane')
      permit.with_scope('p', 'e').users.get('jane')
      permit.users.get('jane')
      scopes = asked.map { |line| line[%r{/facts/(.+)/users}, 1] }

      expect(scopes).to eq(%w[default/dev p/e default/dev])
      expect(server.requests.map(&:connection)).to eq([1, 1, 1])
    end

    it 'can have a project without an environment' do
      server.reply(200, [])
      view = permit.with_scope('p')
      view.projects.list

      expect { view.users.get('jane') }
        .to raise_error(Permit::StateError, 'The scope of this client has no environment.')
    end

    it 'refuses a scope that is not valid' do
      expect { permit.with_scope(nil) }
        .to raise_error(ArgumentError, 'project is nil. Use a String.')
      expect { permit.with_scope('p', 'a/b') }
        .to raise_error(ArgumentError, 'environment holds a slash.')
    end

    it 'has another time limit for the API and the PDP, and keeps the scope' do
      2.times { server.stall(5) }
      view = permit.with_scope('p', 'e').with_timeout(0.1)

      expect { view.users.get('jane') }.to raise_error(Permit::TimeoutError, / within 0\.1 s\./)
      expect { view.role_assignments.list }.to raise_error(Permit::TimeoutError)
      expect(asked).to all include('/p/e/')
    end

    it 'refuses a time limit that is not valid' do
      expect { permit.with_timeout(0) }
        .to raise_error(ArgumentError, 'seconds is 0. Use a number of seconds above 0.')
    end
  end

  describe 'closing' do
    let(:closed) { raise_error(Permit::StateError, 'The client is closed.') }

    it 'refuses the next call of the client and of its views' do
      views = [permit, permit.with_scope('p', 'e'), permit.with_timeout(3)]
      expect(permit.close).to be_nil
      permit.close

      views.each { |view| expect { view.users.get('jane') }.to closed }
      expect { permit.users.all }.to closed
      expect(server.requests).to be_empty
    end

    it 'closes only the view if it is a view' do
      server.reply(200, jane)
      view = permit.with_timeout(3)
      view.close

      expect { view.users.get('jane') }.to closed
      expect(permit.users.get('jane').key).to eq(jane['key'])
    end

    it 'lets a running request end, and closes its connection' do
      server.answer do |socket|
        permit.close
        socket.write(StubServer.http(200, jane))
      end

      expect(permit.users.get('jane').key).to eq(jane['key'])
      sleep(0.01) until server.connected.zero?
    end

    it 'sends no other request after a running one that failed' do
      server.answer do |socket|
        permit.close
        socket.write(StubServer.http(503))
      end

      expect { permit.users.get('jane') }.to raise_error(
        Permit::ConnectionError, 'get_user: the client was closed during the call.'
      )
      expect(asked.size).to eq(1)
    end

    it 'ends the wait before the next request at once' do
      server.reply(503, '', headers: { 'Retry-After' => '20' })
      call = Thread.new do
        permit.users.get('jane')
      rescue Permit::ConnectionError => e
        e
      end
      sleep(0.01) until asked.any? && call.stop?

      expect(seconds { [permit.close, call.join] }).to be < 1
      expect(call.value.message).to eq('get_user: the client was closed during the call.')
    end
  end
end
