# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::ProxyConfigs do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:stored) { reply_for('proxyConfigs.create/all') }

  def create(**fields)
    permit.proxy_configs.create(key: 'p', name: 'P', mapping_rules: [], **fields)
  end

  describe 'the kind of the secret' do
    {
      'Bearer' => -> { Permit::ProxyConfigSecret.bearer('a-token') },
      'Basic' => -> { Permit::ProxyConfigSecret.basic('jane', 'pw7') },
      'Headers' => -> { Permit::ProxyConfigSecret.headers('X-Key' => 'pw7') }
    }.each do |mechanism, secret|
      it "is sent as #{mechanism}" do
        server.reply(200, stored)
        create(secret: secret.call)
        expect(sent).to include('auth_mechanism' => mechanism)

        server.reply(200, stored)
        permit.proxy_configs.update('p', secret: secret.call)
        expect(sent).to include('auth_mechanism' => mechanism)
      end
    end

    it 'cannot be another one than the caller says' do
      expect { create(secret: Permit::ProxyConfigSecret.bearer('a-token'), auth_mechanism: 'Basic') }
        .to raise_error(ArgumentError, 'auth_mechanism is not Bearer, which the secret needs. ' \
                                       'Leave it out.')
    end

    it 'has to be said for a secret that was read and can be of two kinds' do
      secret = Permit::Models::ProxyConfigRead.load(stored.merge('secret' => 'a:b'), 'x').secret

      expect { create(secret: secret) }.to raise_error(
        ArgumentError, 'The secret was read from a proxy config, and can be a bearer token or a ' \
                       'user name and password. Also set the auth_mechanism of that proxy config.'
      )
      server.reply(200, stored)
      create(secret: secret, auth_mechanism: 'Basic')
      expect(sent).to include('secret' => 'a:b', 'auth_mechanism' => 'Basic')
    end
  end

  it 'keeps every form of the secret and of a header out of an error' do
    encoded = ['jane:pw7'].pack('m0')
    server.reply(400, { message: "jane:pw7 and pw7 and #{encoded} and a-long-header, not short" })
    rules = [{ url: 'https://a.example', http_method: 'get', resource: 'r',
               headers: { 'X-A' => 'a-long-header', 'X-B' => 'short' } }]
    error = error_of do
      create(secret: Permit::ProxyConfigSecret.basic('jane', 'pw7'), mapping_rules: rules)
    end

    expect(error.detail)
      .to eq('[REDACTED] and [REDACTED] and [REDACTED] and [REDACTED], not short')
  end
end
