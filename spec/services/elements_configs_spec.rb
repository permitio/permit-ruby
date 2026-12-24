# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::ElementsConfigs do
  include ErrorHelpers

  include_context 'with a stub server'

  it 'keeps the webhook of a request out of an error' do
    webhook = { url: 'https://hook.example/canary', bearer_token: 'pw7' }
    server.always { |request| [400, { message: "bad #{request.body}" }] }
    levels = { 'LEVEL_1' => ['admin'] }
    created = { key: 'c', name: 'C', elements_type: 'audit_logs', settings: {} }
    errors = [
      error_of { permit.elements_configs.create(created.merge(roles_to_levels: levels, webhook:)) },
      error_of { permit.elements_configs.update('c', roles_to_levels: levels, webhook: webhook) }
    ]

    errors.each do |error|
      expect(error.detail).to include('[REDACTED]')
      expect(everything_in(error)).not_to match(/canary|pw7/)
    end
  end
end
