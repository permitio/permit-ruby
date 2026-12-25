# frozen_string_literal: true

require 'pp'
require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::UserInvites do
  include ErrorHelpers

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

    it 'refuses nil for the resource instance, because the role would be for the whole tenant' do
      expect { permit.user_invites.create(**needed, resource_instance_id: nil) }.to raise_error(
        ArgumentError, 'UserInviteCreate.resource_instance_id is nil. Leave it out.'
      )
      expect(server.requests).to be_empty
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

    it 'keeps the text of a refusal out of the message, because it can have personal data' do
      said = 'The invite is for bea@example.org'
      server.reply(400, { id: 'request-1', error_code: 'REFUSED', title: said, message: said,
                          additional_info: { email: 'bea@example.org' } })
      error = error_of { permit.user_invites.approve('1', email: 'a@example.com', key: 'jane') }

      expect(error).to have_attributes(
        message: 'approve_user_invite: status 400 REFUSED (request request-1). Check that the ' \
                 'invite is not approved already, and that the email is that of the invite.',
        detail: said, additional_info: { 'email' => 'bea@example.org' }
      )
      expect([error.inspect, error.full_message, PP.pp(error, +'')].join).not_to include('bea@')
    end

    it 'says in the message what the API says about another status' do
      server.reply(404, { message: 'No such invite' })
      error = error_of { permit.user_invites.approve('1', email: 'a@example.com', key: 'jane') }

      expect(error.message).to eq('approve_user_invite: status 404: No such invite.')
    end
  end
end
