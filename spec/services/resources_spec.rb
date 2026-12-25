# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Resources do
  include_context 'with a stub server'

  let(:document) { reply_for('resources.get/all') }

  describe '#create' do
    it 'takes the parts of the resource as Hashes, with Symbols as names' do
      server.reply(200, document)
      permit.resources.create(key: 'document', name: 'Document', description: nil,
                              actions: { read: {}, share: { name: 'Share' } },
                              attributes: { pages: { type: :number } },
                              relations: { parent: :folder })

      expect(sent).to eq('key' => 'document', 'name' => 'Document',
                         'actions' => { 'read' => {}, 'share' => { 'name' => 'Share' } },
                         'attributes' => { 'pages' => { 'type' => 'number' } },
                         'relations' => { 'parent' => 'folder' })
    end

    it 'refuses a field that a part does not have' do
      actions = { read: { title: 'Read' } }

      expect { permit.resources.create(key: 'document', name: 'Document', actions: actions) }
        .to raise_error(ArgumentError, /has no field "title"\. It has attributes, description, name/)
      expect(server.requests).to be_empty
    end
  end

  describe '#list' do
    it 'finds resources by the values of their type attributes' do
      server.reply(200, { 'data' => [document], 'total_count' => 6, 'page_count' => 1 })
      page = permit.resources.list(attributes: { owner: :billing, internal: false },
                                   include_total_count: true)

      expect(page.map(&:key)).to eq([document['key']])
      expect(page.total_count).to eq(6)
      expect(asked).to eq(['GET /v2/schema/default/dev/resources?include_total_count=true&' \
                           'attr_owner=billing&attr_internal=false&page=1'])
    end
  end

  # What the new definition leaves out would remove every action.
  it 'refuses a change without the actions that would remove all of them' do
    expect { permit.resources.replace('document', name: 'Document') }
      .to raise_error(ArgumentError, 'replacement: missing keyword: :actions')
    expect { permit.resources.update('document', actions: nil) }
      .to raise_error(ArgumentError, 'ResourceUpdate.actions is nil. Leave it out.')
    expect(server.requests).to be_empty
  end

  it 'refuses a key that leads to something else' do
    ['document/actions/read', '..'].each do |key|
      expect { permit.resources.delete(key) }.to raise_error(ArgumentError, /\Aresource_id /)
    end
    expect(server.requests).to be_empty
  end
end
