# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::ElementsConfigs do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:levels) { { 'LEVEL_1' => ['admin'] } }

  # The detail of the error, if the API refuses an update with this token and says this.
  def detail(message, token)
    server.reply(400, { message: message })
    webhook = { url: 'https://hook.example', bearer_token: token }
    error_of { permit.elements_configs.update('c', roles_to_levels: levels, webhook: webhook) }
      .detail
  end

  it 'keeps the webhook of a request out of an error' do
    webhook = { url: 'https://hook.example/canary', bearer_token: 'pw7' }
    server.always { |request| [400, { message: "bad #{request.body}" }] }
    config = { key: 'c', name: 'C', elements_type: 'audit_log', settings: {}, webhook: webhook }
    errors = [
      error_of { permit.elements_configs.create(config.merge(roles_to_levels: levels)) },
      error_of { permit.elements_configs.update('c', roles_to_levels: levels, webhook: webhook) }
    ]

    errors.each do |error|
      expect(error.detail).to include('[REDACTED]')
      expect(everything_in(error)).not_to match(/canary|pw7/)
    end
  end

  it 'also hides a token that the API repeats without its scheme' do
    expect(detail('cannot use pw7', 'Bearer pw7')).to eq('cannot use [REDACTED]')
    expect(detail('cannot use pw7', " basic  pw7\n")).to eq('cannot use [REDACTED]')
  end
end
