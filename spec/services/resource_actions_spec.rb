# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceActions do
  include_context 'with a stub server'

  let(:read) { reply_for('resourceActions.get/all') }

  it 'takes a nil description as none for a new action, and removes that of an old one' do
    2.times { server.reply(200, read) }
    permit.resource_actions.create('document', key: 'read', name: 'Read', description: nil)
    permit.resource_actions.update('document', 'read', description: nil)

    expect(server.requests.map { |request| JSON.parse(request.body) })
      .to eq([{ 'key' => 'read', 'name' => 'Read' }, { 'description' => nil }])
  end

  it 'finds actions by the text of their attributes on every page' do
    server.reply(200, [read])
    server.reply(200, [])
    found = permit.resource_actions.all('document', attributes: { risk: 0.5, public: true })

    expect(found.map(&:key)).to eq([read['key']])
    expect(asked).to eq([1, 2].map do |page|
      'GET /v2/schema/default/dev/resources/document/actions?' \
        "attr_risk=0.5&attr_public=true&page=#{page}&per_page=100"
    end)
  end

  it 'refuses a key that would delete the resource in place of the action' do
    expect { permit.resource_actions.delete('document', '..') }
      .to raise_error(ArgumentError, /\Aaction_id /)
    expect(server.requests).to be_empty
  end
end
