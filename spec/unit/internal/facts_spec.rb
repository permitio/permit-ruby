# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe 'Permit::Internal::Facts' do
  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }
  let(:api) { stub_server }
  let(:permit) { client(api_url: api.url, facts_via_pdp: true) }

  # The two headers about the wait, of the last request to the PDP.
  def wait_headers = server.requests.last.headers.values_at('x-wait-timeout', 'x-timeout-policy')

  describe 'without a PDP container' do
    it 'sends facts to the API' do
      api.reply(200, jane)
      client(api_url: api.url).users.get('jane')

      expect(api.requests.map(&:target)).to eq(['/v2/facts/default/dev/users/jane'])
    end

    it 'cannot wait' do
      expect { client.users.wait_for_sync(5) }.to raise_error(
        Permit::StateError, 'Only the PDP container waits for the sync. Create the client with ' \
                            'facts_via_pdp: true.'
      )
    end
  end

  describe 'with a PDP container' do
    it 'sends facts there, without the scope and without a wait' do
      server.reply(200, jane)
      permit.users.get('jane')

      expect(asked).to eq(['GET /facts/users/jane'])
      expect(wait_headers).to eq([nil, nil])
    end

    it 'sends everything else to the API' do
      api.reply(204)
      permit.roles.delete('admin')

      expect(api.requests.map(&:target)).to eq(['/v2/schema/default/dev/roles/admin'])
    end

    it 'refuses a key that the container reads as a part of its URL' do
      expect { permit.users.get('a?b') }.to raise_error(ArgumentError, /\Auser_id holds /)
    end

    it 'names the PDP in an error' do
      server.reply(401)

      expect { permit.users.get('jane') }
        .to raise_error(Permit::UnauthorizedError, /the PDP runs with the same API key/)
    end

    it 'sends facts with the time limit of the API' do
      server.stall(5)
      permit = client(facts_via_pdp: true, api_timeout: 0.1, pdp_timeout: 9)

      expect { permit.users.get('jane') }.to raise_error(Permit::TimeoutError, / within 0\.1 s\./)
    end

    it 'cannot use another scope' do
      expect { permit.with_scope('p', 'e').with_timeout(3).users.get('jane') }.to raise_error(
        Permit::StateError, 'get_user cannot use the scope of with_scope, because facts go ' \
                            'through the PDP, which acts on the environment of its own API key. ' \
                            'Use a client without facts_via_pdp for another scope.'
      )
    end
  end

  describe 'waiting for the sync' do
    it 'sends the wait of the client, except with a call that cannot wait' do
      permit = client(facts_via_pdp: true, wait_for_sync: 2, sync_policy: :fail)
      2.times { server.reply(200, jane) }
      permit.users.create(key: 'jane')
      expect(wait_headers).to eq(%w[2 fail])

      permit.users.get('jane')
      expect(wait_headers).to eq([nil, nil])
    end

    it 'sends the wait of a service, and leaves the service alone' do
      2.times { server.reply(200, jane) }
      permit.users.wait_for_sync(0.5, policy: 'ignore').create(key: 'jane')
      expect(wait_headers).to eq(%w[0.5 ignore])

      permit.users.create(key: 'jane')
      expect(wait_headers).to eq([nil, nil])
    end

    it 'keeps the policy of the client' do
      permit = client(facts_via_pdp: true, wait_for_sync: 2, sync_policy: :fail)
      server.reply(200, jane)
      permit.users.wait_for_sync(9).create(key: 'jane')

      expect(wait_headers).to eq(%w[9 fail])
    end

    it 'does not keep the wait of a service in a copy of the copy' do
      settings = { nil => nil, ignore: 'ignore' }
      sent = settings.keys.map do |policy|
        server.reply(200, jane)
        permit = client(facts_via_pdp: true, wait_for_sync: 2, sync_policy: policy)
        permit.users.wait_for_sync(5, policy: :fail).wait_for_sync(9).create(key: 'jane')
        wait_headers
      end

      expect(sent).to eq(settings.values.map { |policy| ['9', policy] })
    end

    it 'gives the call that much more time' do
      2.times { server.reply(200, jane, delay: 0.3) }
      users = permit.with_timeout(0.1).users

      expect(users.wait_for_sync(1).create(key: 'jane').key).to eq(jane['key'])
      expect { users.create(key: 'jane') }.to raise_error(Permit::TimeoutError, / within 0\.1 s\./)
    end

    it 'refuses a call that cannot wait' do
      expect { permit.users.wait_for_sync(5).get('jane') }.to raise_error(
        Permit::StateError, 'The PDP does not wait for get_user. Call it on the service without ' \
                            'wait_for_sync.'
      )
    end

    it 'refuses a wrong wait' do
      expect { permit.users.wait_for_sync(-1) }
        .to raise_error(ArgumentError, 'seconds is -1. Use a number of seconds from 0.')
      expect { permit.users.wait_for_sync(1, policy: :stop) }
        .to raise_error(ArgumentError, 'The sync policy is neither :ignore nor :fail.')
    end

    it 'says that the change is made if it did not arrive' do
      server.reply(424)

      expect { permit.users.wait_for_sync(1, policy: :fail).create(key: 'jane') }
        .to raise_error(Permit::ApiError, /424\. Permit made the change, and it did not reach /)
    end
  end
end
