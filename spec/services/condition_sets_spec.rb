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
  end

  describe '#update' do
    it 'refuses nil conditions, because an empty set would not take access away' do
      expect { permit.condition_sets.update('staff', conditions: nil) }
        .to raise_error(ArgumentError, 'ConditionSetUpdate.conditions is nil. Leave it out.')
      expect(server.requests).to be_empty
    end
  end
end
