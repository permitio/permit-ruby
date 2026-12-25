# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::PolicyGuards do
  include_context 'with a stub server'

  let(:rule) do
    { resource_key: 'document', action_key: 'read', role_key: 'viewer', is_allowed: true }
  end

  # The bodies of the calls that start a task.
  let(:bodies) { { associate_project: { project_id: 'shop' }, create_rule: rule } }

  %i[associate_project create_rule].each do |name|
    describe "##{name}" do
      it 'gives the API its wait on top of the time limit' do
        server.stall(5)
        guards = permit.with_timeout(0.1).policy_guards

        expect { guards.public_send(name, 'company', wait: 0.2, **bodies.fetch(name)) }
          .to raise_error(Permit::TimeoutError, / within 0\.3 s\./)
        expect(asked.first).to end_with('?wait=0.2')
      end

      it 'returns a task that failed, and raises nothing' do
        error = { id: 'e', title: 'Failed', error_code: 'NOT_FOUND', message: 'No such project' }
        server.reply(200, { task_id: 't', status: 'failure', result: nil, error: error })
        task = permit.policy_guards.public_send(name, 'company', bodies.fetch(name), wait: 10)

        expect(task.status).to eq(Permit::Models::TaskStatus::FAILURE)
        expect(task.error.message).to eq('No such project')
      end
    end
  end

  describe '#create_rule' do
    it 'refuses to guess whether the rule allows' do
      ['false', 0, nil].each do |value|
        expect { permit.policy_guards.create_rule('company', rule.merge(is_allowed: value)) }
          .to raise_error(ArgumentError, /\APolicyGuardRuleCreate\.is_allowed is /)
      end
      expect { permit.policy_guards.create_rule('company', rule.except(:is_allowed)) }
        .to raise_error(ArgumentError, 'rule: missing keyword: :is_allowed')
      expect(server.requests).to be_empty
    end
  end
end
