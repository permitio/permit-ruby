# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Groups do
  include_context 'with a stub server'

  let(:group) { reply_for('groups.create/all') }

  # The user is the first argument, and the last part of the path.
  describe 'the members' do
    it 'are added to the group and removed from it, and not the reverse' do
      server.reply(200, group)
      server.reply(204)
      permit.groups.assign_user_to_group('jane', 'team:support', tenant: 'acme')
      permit.groups.remove_user_from_group('jane', 'team:support', tenant: 'acme')

      path = '/v2/schema/default/dev/groups/team%3Asupport/users/jane'
      expect(asked).to eq(["PUT #{path}", "DELETE #{path}"])
      expect(sent).to eq('tenant' => 'acme')
    end
  end

  describe '#join_group' do
    it 'names the group that joins in the path, and the other one in the body' do
      server.reply(200, group)
      permit.groups.join_group('backend', group_instance_key: 'engineering')

      expect(asked).to eq(['PUT /v2/schema/default/dev/groups/backend/assign_group'])
      expect(sent).to eq('group_instance_key' => 'engineering')
    end

    it 'is not sent again after a lost reply, because the API refuses a second request' do
      server.drop

      expect { permit.groups.join_group('backend', group_instance_key: 'engineering') }
        .to raise_error(Permit::ConnectionError)
      expect(server.requests.size).to eq(1)
    end
  end

  describe '#leave_group' do
    it 'names the group that leaves in the path, and the other one in the body' do
      server.reply(204)
      permit.groups.leave_group('backend', group_instance_key: 'engineering')

      expect(asked).to eq(['DELETE /v2/schema/default/dev/groups/backend/assign_group'])
      expect(sent).to eq('group_instance_key' => 'engineering')
    end
  end

  describe '#assign_role_to_group' do
    let(:viewer) { { role: 'viewer', resource: 'document', tenant: 'acme' } }

    it 'refuses a role without an object, which would not say what the group may access' do
      expect { permit.groups.assign_role_to_group('support', **viewer) }
        .to raise_error(ArgumentError, 'role: missing keyword: :resource_instance')
      expect { permit.groups.assign_role_to_group('support', **viewer, resource_instance: nil) }
        .to raise_error(ArgumentError, /\AGroupAddRole.resource_instance is nil/)
      expect(server.requests).to be_empty
    end
  end

  # The four lists below a group are easy to mix up.
  {
    all_children: 'children', all_parents: 'parents', all_roles: 'roles', all_users: 'users'
  }.each do |name, path|
    it "reads each page of the #{path} with #{name}" do
      server.reply(200, reply_for("groups.list#{path.capitalize}/all"))
      server.reply(200, { data: [], total_count: 7, page_count: 4 })

      expect(permit.groups.public_send(name, 'support').count).to eq(1)
      list = "GET /v2/schema/default/dev/groups/support/#{path}"
      expect(asked).to eq(["#{list}?page=1&per_page=100", "#{list}?page=2&per_page=100"])
    end
  end
end
