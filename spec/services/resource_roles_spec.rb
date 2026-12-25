# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceRoles do
  include_context 'with a stub server'

  let(:editor) { reply_for('resourceRoles.get/all') }
  let(:rule) { { role: 'owner', on_resource: 'folder', linked_by_relation: 'parent' } }
  let(:without_list) { [{}, { 'roles' => nil }, { 'roles' => {} }] }

  %i[ancestors descendants].each do |method|
    describe "##{method}" do
      it 'does not take a reply without the list for a role without relatives' do
        without_list.each do |body|
          server.reply(200, body)

          expect { permit.resource_roles.public_send(method, 'document', 'editor') }
            .to raise_error(Permit::UnexpectedResponseError)
        end
      end
    end
  end

  %i[assign_permissions remove_permissions].each do |method|
    describe "##{method}" do
      it 'refuses one permission that is not in an Array' do
        expect { permit.resource_roles.public_send(method, 'document', 'editor', 'read') }
          .to raise_error(ArgumentError, 'permissions is a String. Use an Array.')
        expect(server.requests).to be_empty
      end
    end
  end

  %i[create_role_derivation delete_role_derivation].each do |method|
    describe "##{method}" do
      it 'refuses a rule without its relation' do
        incomplete = rule.except(:linked_by_relation)

        expect { permit.resource_roles.public_send(method, 'document', 'editor', incomplete) }
          .to raise_error(ArgumentError, 'rule: missing keyword: :linked_by_relation')
        expect(server.requests).to be_empty
      end
    end
  end

  describe '#all' do
    it 'starts at the given page' do
      server.reply(200, [editor])
      server.reply(200, [])

      expect(permit.resource_roles.all('document', page: 3, per_page: 1).count).to eq(1)
      expect(asked)
        .to eq(['GET /v2/schema/default/dev/resources/document/roles?page=3&per_page=1',
                'GET /v2/schema/default/dev/resources/document/roles?page=4&per_page=1'])
    end
  end

  describe '#create' do
    it 'leaves out a description that is nil' do
      server.reply(200, editor)
      permit.resource_roles.create('document', key: 'editor', name: 'Editor', description: nil)

      expect(sent).to eq('key' => 'editor', 'name' => 'Editor')
    end
  end

  describe '#update' do
    it 'sends a derivation with its settings, which the API calls `when`' do
      server.reply(200, editor)
      with_settings = { **rule, settings: { no_direct_roles_on_object: true } }
      permit.resource_roles.update('document', 'editor',
                                   granted_to: { users_with_role: [with_settings] })

      expect(sent).to eq('granted_to' => { 'users_with_role' => [
                           { **rule.transform_keys(&:to_s),
                             'when' => { 'no_direct_roles_on_object' => true } }
                         ] })
    end

    it 'sends false for a condition that the settings leave out' do
      server.reply(200, editor)
      permit.resource_roles.update('document', 'editor', granted_to: { settings: {} })

      expect(sent).to eq('granted_to' => { 'when' => { 'no_direct_roles_on_object' => false } })
    end
  end

  describe '#create_role_derivation' do
    it 'keeps the role that users get apart from the role that they must have' do
      server.reply(200, reply_for('resourceRoles.createRoleDerivation/all'))
      permit.resource_roles.create_role_derivation('document', 'editor', **rule)

      expect(asked)
        .to eq(['POST /v2/schema/default/dev/resources/document/roles/editor/implicit_grants'])
      expect(sent).to eq(rule.transform_keys(&:to_s))
    end
  end

  describe '#update_role_derivation_conditions' do
    it 'sends false for a condition that the caller leaves out' do
      2.times { server.reply(200, { 'no_direct_roles_on_object' => false }) }
      given = [{}, Permit::Models::RoleDerivationSettings.new]
      results = given.map do |conditions|
        permit.resource_roles.update_role_derivation_conditions('document', 'editor', conditions)
      end

      expect(results.map(&:no_direct_roles_on_object)).to eq([false, false])
      expect(server.requests.map { |request| JSON.parse(request.body) })
        .to eq([{ 'no_direct_roles_on_object' => false }] * 2)
    end
  end
end
