# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Roles do
  include_context 'with a stub server'

  let(:editor) { reply_for('roles.get/all') }
  let(:without_list) { [{}, { 'roles' => nil }, { 'roles' => {} }] }

  %i[ancestors descendants].each do |method|
    describe "##{method}" do
      it 'does not take a reply without the list for a role without relatives' do
        without_list.each do |body|
          server.reply(200, body)

          expect { permit.roles.public_send(method, 'editor') }
            .to raise_error(Permit::UnexpectedResponseError)
        end
      end
    end
  end

  %i[assign_permissions remove_permissions].each do |method|
    describe "##{method}" do
      it 'refuses one permission that is not in an Array' do
        expect { permit.roles.public_send(method, 'editor', 'document:read') }
          .to raise_error(ArgumentError, 'permissions is a String. Use an Array.')
        expect(server.requests).to be_empty
      end
    end
  end

  describe '#all' do
    it 'starts at the given page, and asks for each one with the attributes' do
      server.reply(200, { 'data' => [editor] })
      server.reply(200, { 'data' => [] })
      roles = permit.roles.all(attributes: { tier: 'gold' }, page: 3, per_page: 1)

      expect(roles.count).to eq(1)
      expect(asked).to eq(['GET /v2/schema/default/dev/roles?attr_tier=gold&page=3&per_page=1',
                           'GET /v2/schema/default/dev/roles?attr_tier=gold&page=4&per_page=1'])
    end
  end

  describe '#bulk_replace' do
    it 'takes tenant roles and roles of resources in one list' do
      server.reply(200, { created: ['document#editor'], updated: ['admin'] })
      roles = [{ key: 'editor', name: 'Editor', resource: 'document' },
               Permit::Models::RoleCreateBulk.new(key: 'admin', name: 'Admin')]
      result = permit.roles.bulk_replace(roles)

      expect([result.created, result.updated]).to eq([['document#editor'], ['admin']])
      expect(sent).to eq('operations' => [
                           { 'key' => 'editor', 'name' => 'Editor', 'resource' => 'document' },
                           { 'key' => 'admin', 'name' => 'Admin' }
                         ])
    end

    it 'sends no role if one of them is not valid, and says which' do
      expect { permit.roles.bulk_replace([{ key: 'editor', name: 'Editor' }, { key: 'admin' }]) }
        .to raise_error(ArgumentError, 'roles[1]: missing keyword: :name')
      expect(server.requests).to be_empty
    end
  end

  describe '#create' do
    it 'leaves out a description that is nil' do
      server.reply(200, editor)
      permit.roles.create(key: 'editor', name: 'Editor', description: nil)

      expect(sent).to eq('key' => 'editor', 'name' => 'Editor')
    end
  end

  describe '#update' do
    it 'sends an empty Array, which removes every item' do
      server.reply(200, editor)
      permit.roles.update('editor', permissions: [], extended_roles: [])

      expect(sent).to eq('permissions' => [], 'extends' => [])
    end
  end
end
