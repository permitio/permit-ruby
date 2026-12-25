# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::UserInvites do
  include_context 'with a stub server'

  let(:invite) { reply_for('userInvites.get/all') }
  let(:needed) { { email: 'a@example.com', role_id: 'r', tenant_id: 't', status: 'pending' } }
  let(:unknown) do
    { 'first_name' => nil, 'key' => nil, 'last_name' => nil, 'resource_instance_id' => nil }
  end

  describe '#create' do
    it 'sends null for what is not known, whether it is nil or left out' do
      2.times { server.reply(200, invite) }
      permit.user_invites.create(needed)
      permit.user_invites.create(**needed, first_name: nil, key: nil)

      expect(server.requests.map { |request| JSON.parse(request.body) })
        .to eq([needed.transform_keys(&:to_s).merge(unknown)] * 2)
    end
  end

  describe '#update' do
    it 'refuses to guess what is left out, because null removes a value' do
      expect { permit.user_invites.update('1', **needed, key: 'jane') }
        .to raise_error(ArgumentError, 'update: missing keyword: :first_name, :last_name, ' \
                                       ':resource_instance_id')
      expect(server.requests).to be_empty
    end

    it 'can take the other values from the invite that was read' do
      2.times { server.reply(200, invite.merge(unknown, 'key' => 'jane')) }
      read = permit.user_invites.get('1')
      kept = read.to_h.slice(:email, :first_name, :key, :last_name, :resource_instance_id,
                             :role_id, :status, :tenant_id)
      permit.user_invites.update(read.id, **kept, last_name: 'Smith')

      expect(sent).to eq(invite.slice('email', 'role_id', 'status', 'tenant_id')
                               .merge(unknown, 'key' => 'jane', 'last_name' => 'Smith'))
    end
  end

  describe '#approve' do
    it 'returns the user, and not the invite' do
      server.reply(200, reply_for('users.get/all'))
      user = permit.user_invites.approve('1', email: 'a@example.com', key: 'jane', attributes: nil)

      expect(user).to be_a(Permit::Models::UserRead)
      expect(sent).to eq('attributes' => nil, 'email' => 'a@example.com', 'key' => 'jane')
    end
  end
end
