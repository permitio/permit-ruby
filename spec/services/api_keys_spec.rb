# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::ApiKeys do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:key) { reply_for('apiKeys.get/all') }

  it 'does not ask for the scope of the API key' do
    server.reply(200, [])
    server.reply(200, key)
    api_keys = client(project: nil, environment: nil).api_keys
    api_keys.list(project: 'p1')
    api_keys.get_environment_key('shop', 'dev')

    expect(asked).to eq(['GET /v2/api-key?proj_id=p1&page=1', 'GET /v2/api-key/shop/dev'])
  end

  describe '#get' do
    it 'refuses the ID scope, because its path is that of get_scope' do
      message = "api_key_id is 'scope', and the API reads that path as Permit::Client#get_scope. " \
                'Use the ID of a key.'

      ['scope', :scope].each do |id|
        expect { permit.api_keys.get(id) }.to raise_error(ArgumentError, message)
      end
      expect(server.requests).to be_empty
    end

    it 'takes a project and an environment with the key scope' do
      server.reply(200, key)
      permit.api_keys.get_environment_key('scope', 'scope')

      expect(asked).to eq(['GET /v2/api-key/scope/scope'])
    end
  end

  describe '#rotate_secret' do
    it 'is sent once, because each rotation revokes the secret of the one before' do
      statuses = [429, 500, 502, 503, 504]
      statuses.each { |status| server.reply(status) }
      server.drop
      errors = Array.new(6) { error_of { permit.api_keys.rotate_secret('k1') } }

      expect(errors.first(5).map(&:status)).to eq(statuses)
      expect(errors.last).to be_a(Permit::ConnectionError)
      expect(asked).to eq(['POST /v2/api-key/k1/rotate-secret'] * 6)
    end

    it 'keeps the new secret out of the error for a reply that it cannot use' do
      server.reply(200, key.merge('id' => 1, 'secret' => 'canary-canary'))
      server.cut(200, '{"secret":"canary-canary",')
      errors = Array.new(2) { error_of { permit.api_keys.rotate_secret('k1') } }

      expect(errors)
        .to match([be_a(Permit::UnexpectedResponseError), be_a(Permit::ConnectionError)])
      errors.each { |error| expect(everything_in(error)).not_to include('canary') }
    end
  end
end
