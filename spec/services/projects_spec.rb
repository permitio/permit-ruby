# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::Projects do
  include_context 'with a stub server'

  let(:shop) { reply_for('projects.get/all') }

  it 'does not ask for the scope of the API key' do
    server.reply(200, [shop])
    server.reply(200, shop)
    projects = client(project: nil, environment: nil).projects
    projects.list
    projects.get('shop')

    expect(asked).to eq(['GET /v2/projects?page=1', 'GET /v2/projects/shop'])
  end

  describe '#create' do
    it 'sends an empty list, which asks for a project without environments' do
      server.reply(200, shop)
      permit.projects.create(key: 'shop', name: 'Shop', initial_environments: [])

      expect(sent).to eq('key' => 'shop', 'name' => 'Shop', 'initial_environments' => [])
    end

    it 'names the environment that is not valid' do
      environments = [{ key: 'dev', name: 'Dev' }, { key: 'test' }]

      message = 'ProjectCreate.initial_environments[1]: missing keyword: :name'

      expect { permit.projects.create(key: 'a', name: 'A', initial_environments: environments) }
        .to raise_error(ArgumentError, message)
      expect(server.requests).to be_empty
    end
  end
end
