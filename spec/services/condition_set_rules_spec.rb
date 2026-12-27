# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ConditionSetRules do
  include_context 'with a stub server'

  describe '#create' do
    it 'returns every rule that the API created' do
      rule = reply_for('conditionSetRules.create/all').first
      server.reply(200, [rule, rule.merge('key' => 'second')])
      rules = permit.condition_set_rules.create(user_set: 'staff', permission: 'document:read',
                                                resource_set: 'drafts')

      expect(rules.map(&:key)).to eq([rule['key'], 'second'])
    end
  end

  describe '#delete' do
    it 'takes its own model in place of a Hash' do
      server.reply(204)
      rule = { user_set: 'staff', permission: 'document:read', resource_set: 'drafts' }
      permit.condition_set_rules.delete(Permit::Models::ConditionSetRuleRemove.new(**rule))

      expect(sent).to eq(rule.transform_keys(&:name))
    end
  end

  %i[create delete].each do |name|
    describe "##{name}" do
      it 'refuses a rule without a value for each of its three parts' do
        rule = { user_set: 'staff', permission: 'document:read', resource_set: 'drafts' }

        rule.each_key do |part|
          expect { permit.condition_set_rules.public_send(name, rule.except(part)) }
            .to raise_error(ArgumentError, "rule: missing keyword: :#{part}")
          expect { permit.condition_set_rules.public_send(name, rule.merge(part => nil)) }
            .to raise_error(ArgumentError, /\.#{part} is nil\. It needs a value\.\z/)
        end
        expect(server.requests).to be_empty
      end
    end
  end
end
