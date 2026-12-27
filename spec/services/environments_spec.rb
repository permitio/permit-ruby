# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Environments do
  include_context 'with a stub server'

  let(:environments) { permit.environments }
  let(:staging) { reply_for('environments.get/all') }
  let(:target) { { existing: 'staging' } }

  # A task as the API returns it.
  def task(status, **parts) = { task_id: 't 1', status: status, result: nil, error: nil, **parts }

  it 'does not ask for the scope of the API key' do
    server.reply(200, [staging])
    server.reply(200, staging)
    environments = client(project: nil, environment: nil).environments
    environments.list('shop')
    environments.get('shop', 'dev')

    expect(asked).to eq(['GET /v2/projects/shop/envs?page=1', 'GET /v2/projects/shop/envs/dev'])
  end

  describe '#copy' do
    it 'is not sent again after a lost connection, because the first copy can still run' do
      server.drop

      expect { environments.copy('shop', 'dev', target_environment: target) }
        .to raise_error(Permit::ConnectionError)
      expect(server.requests.size).to eq(1)
    end
  end

  describe '#start_copy' do
    it 'gives a task that can be followed to its end' do
      server.reply(202, task('processing'))
      server.reply(200, task('processing'))
      server.reply(200, task('success', result: staging))

      copy = environments.start_copy('shop', 'dev', target_environment: target)
      while copy.status == Permit::Models::TaskStatus::PROCESSING
        copy = environments.get_copy_result('shop', 'dev', copy.task_id, wait: 20)
      end

      expect(copy.result.key).to eq(staging['key'])
      result = 'GET /v2/projects/shop/envs/dev/copy/async/t%201/result?wait=20'
      expect(asked).to eq(['POST /v2/projects/shop/envs/dev/copy/async', result, result])
    end

    it 'adds the wait to the time limit of the call' do
      server.stall(5)
      environments = permit.with_timeout(0.1).environments

      expect { environments.start_copy('shop', 'dev', { target_environment: target }, wait: 0.2) }
        .to raise_error(Permit::TimeoutError, / within 0\.3 s\./)
    end
  end

  describe '#get_copy_result' do
    it 'returns a copy that failed, with the reason' do
      error = { id: 'e1', title: 'Conflict', error_code: 'DUPLICATE_ENTITY', message: 'It exists' }
      server.reply(200, task('failure', error: error))
      copy = environments.get_copy_result('shop', 'dev', 't 1')

      expect(copy).to have_attributes(status: 'failure', result: nil)
      expect(copy.error.message).to eq('It exists')
    end
  end
end
