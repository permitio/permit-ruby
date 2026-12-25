# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceRelations do
  include_context 'with a stub server'

  describe '#create' do
    it 'defines the relation on its object, and names the subject' do
      server.reply(200, reply_for('resourceRelations.create/all'))
      permit.resource_relations.create('document', key: 'parent', name: 'Parent',
                                                   subject_resource: 'folder', description: nil)

      expect(asked).to eq(['POST /v2/schema/default/dev/resources/document/relations'])
      expect(sent).to eq('key' => 'parent', 'name' => 'Parent', 'subject_resource' => 'folder')
    end

    it 'refuses a relation without its subject' do
      expect { permit.resource_relations.create('document', key: 'parent', name: 'Parent') }
        .to raise_error(ArgumentError, 'relation: missing keyword: :subject_resource')
      expect(server.requests).to be_empty
    end
  end

  describe '#all' do
    it 'starts at the given page' do
      server.reply(200, [reply_for('resourceRelations.get/all')])
      server.reply(200, [])

      expect(permit.resource_relations.all('document', page: 3, per_page: 1).count).to eq(1)
      expect(asked)
        .to eq(['GET /v2/schema/default/dev/resources/document/relations?page=3&per_page=1',
                'GET /v2/schema/default/dev/resources/document/relations?page=4&per_page=1'])
    end
  end
end
