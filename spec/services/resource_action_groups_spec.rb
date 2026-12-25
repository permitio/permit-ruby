# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceActionGroups do
  include_context 'with a stub server'

  let(:manage) { reply_for('resourceActionGroups.get/all') }

  it 'takes the actions of a group as Strings or Symbols' do
    server.reply(200, manage)
    permit.resource_action_groups.create('document', key: 'manage', name: 'Manage',
                                                     description: nil, actions: [:read, 'write'])

    expect(sent).to eq('key' => 'manage', 'name' => 'Manage', 'actions' => %w[read write])
  end

  # An empty list is a filter that filters nothing in a list, but a value in an update.
  it 'takes all actions out of a group with an empty list, and refuses nil' do
    server.reply(200, manage)
    permit.resource_action_groups.update('document', 'manage', actions: [])

    expect(sent).to eq('actions' => [])
    expect { permit.resource_action_groups.update('document', 'manage', actions: nil) }
      .to raise_error(ArgumentError, 'ResourceActionGroupUpdate.actions is nil. Leave it out.')
    expect(server.requests.size).to eq(1)
  end

  it 'finds action groups by the text of their attributes on every page' do
    server.reply(200, [manage])
    server.reply(200, [])
    found = permit.resource_action_groups.all('document', attributes: { risk: 1.0 })

    expect(found.map(&:key)).to eq([manage['key']])
    expect(asked).to eq([1, 2].map do |page|
      'GET /v2/schema/default/dev/resources/document/action_groups?' \
        "attr_risk=1.0&page=#{page}&per_page=100"
    end)
  end

  it 'refuses a key that would delete the resource in place of the group' do
    expect { permit.resource_action_groups.delete('document', '..') }
      .to raise_error(ArgumentError, /\Aaction_group_id /)
    expect(server.requests).to be_empty
  end
end
