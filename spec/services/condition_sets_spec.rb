# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ConditionSets do
  include_context 'with a stub server'

  let(:set) { reply_for('conditionSets.get/all') }

  describe '#create' do
    it 'sends conditions with Symbols as names, and each number as it is' do
      server.reply(200, set)
      conditions = { allOf: [{ 'user.badge': { equals: 9_007_199_254_740_993 } }] }
      permit.condition_sets.create(key: 'staff', name: 'Staff', type: :userset, conditions:)

      expect(sent).to eq(
        'key' => 'staff', 'name' => 'Staff', 'type' => 'userset',
        'conditions' => { 'allOf' => [{ 'user.badge' => { 'equals' => 9_007_199_254_740_993 } }] }
      )
    end

    it 'refuses a resource without a type, because a user set has no resource' do
      drafts = { key: 'drafts', name: 'Drafts', resource_id: 'document' }
      message = "condition_set has a resource_id and no type. Add type: 'resourceset', because " \
                'without a type it is a user set, which has no resource.'

      expect { permit.condition_sets.create(**drafts) }.to raise_error(ArgumentError, message)
      expect { permit.condition_sets.create(Permit::Models::ConditionSetCreate.new(**drafts)) }
        .to raise_error(ArgumentError, message)
      expect(server.requests).to be_empty
    end

    it 'sends a resource with each type, because the API returns one for a user set too' do
      2.times { server.reply(200, set) }
      copy = { key: 'staff', name: 'Staff', resource_id: 'r1' }
      permit.condition_sets.create(**copy, type: 'userset')
      permit.condition_sets.create(**copy, type: 'resourceset')

      expect(server.requests.map { |one| JSON.parse(one.body).slice('type', 'resource_id') })
        .to eq([{ 'type' => 'userset', 'resource_id' => 'r1' },
                { 'type' => 'resourceset', 'resource_id' => 'r1' }])
    end
  end

  describe '#update' do
    it 'refuses nil conditions, because an empty set would not take access away' do
      expect { permit.condition_sets.update('staff', conditions: nil) }
        .to raise_error(ArgumentError, 'ConditionSetUpdate.conditions is nil. Leave it out.')
      expect(server.requests).to be_empty
    end
  end
end
