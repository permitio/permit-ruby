# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Users do
  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }

  describe '#sync' do
    it 'says whether the user is new' do
      server.reply(201, jane)
      server.reply(200, jane)
      results = Array.new(2) { permit.users.sync(key: 'a b', email: 'a@example.com') }

      expect(results.map(&:created?)).to eq([true, false])
      expect(results.map { |result| result.user.key }).to eq([jane['key']] * 2)
      expect(asked).to eq(['PUT /v2/facts/default/dev/users/a%20b'] * 2)
      expect(sent).to eq('key' => 'a b', 'email' => 'a@example.com')
    end

    it 'is sent again after a conflict' do
      [409, 503].each { |status| server.reply(status) }
      server.reply(200, jane)

      expect(client(max_backoff: 0).users.sync(key: 'jane')).not_to be_created
    end
  end

  describe '#get_assigned_roles' do
    it 'reads all role assignments of the user from the API' do
      api = stub_server
      api.reply(200, [reply_for('users.assignRole/all')])
      api.reply(200, [])
      permit = client(api_url: api.url, facts_via_pdp: true)

      expect(permit.users.get_assigned_roles('jane', tenant: 'acme').map(&:role)).to eq(['editor'])
      expect(api.requests.first.target)
        .to start_with('/v2/facts/default/dev/role_assignments?tenant=acme&user=jane&page=1&')
    end

    it 'refuses a nil tenant instead of reading the roles in every tenant' do
      expect { permit.users.get_assigned_roles('jane', tenant: nil) }
        .to raise_error(ArgumentError, /\Atenant is nil/)
    end
  end

  it 'does not repeat an assignment of the membership role' do
    server.reply(503)

    expect { permit.users.assign_role('jane', role: '__role_tenant_association', tenant: 'acme') }
      .to raise_error(Permit::ServerError)
  end
end
