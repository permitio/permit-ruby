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

  # The secret of a proxy config that the API gave with this text.
  def read_secret(text)
    server.reply(200, stored.merge('secret' => text))
    permit.proxy_configs.get('p').secret
  end

  # The detail of the error for an update that the API refuses with this message.
  def refusal(message, **update)
    server.reply(400, { message: message })
    error_of { permit.proxy_configs.update('p', **update) }.detail
  end

  def rule(**headers)
    { url: 'https://a.example', http_method: 'get', resource: 'r', headers: headers }
  end

  describe 'the auth mechanism' do
    {
      'Bearer' => -> { Permit::ProxyConfigSecret.bearer('a-token') },
      'Basic' => -> { Permit::ProxyConfigSecret.basic('jane', 'pw7') },
      'Headers' => -> { Permit::ProxyConfigSecret.headers('X-Key' => 'pw7') }
    }.each do |mechanism, secret|
      it "is #{mechanism} for such a secret" do
        server.reply(200, stored)
        create(secret: secret.call)
        expect(sent).to include('auth_mechanism' => mechanism)

        server.reply(200, stored)
        permit.proxy_configs.update('p', secret: secret.call)
        expect(sent).to include('auth_mechanism' => mechanism)
      end
    end

    it 'cannot be another one than that of the secret, and cannot be cleared beside it' do
      secret = Permit::ProxyConfigSecret.bearer('a-token')
      message = 'auth_mechanism is not Bearer, which the secret needs. Leave it out.'

      ['Basic', nil].each do |other|
        expect { create(secret: secret, auth_mechanism: other) }
          .to raise_error(ArgumentError, message)
        expect { permit.proxy_configs.update('p', secret: secret, auth_mechanism: other) }
          .to raise_error(ArgumentError, message)
      end
      expect(server.requests).to be_empty
    end

    it 'can be one that this version does not know' do
      server.reply(200, stored)
      create(secret: Permit::ProxyConfigSecret.basic('jane', 'pw7'), auth_mechanism: 'Digest')

      expect(sent).to include('secret' => 'jane:pw7', 'auth_mechanism' => 'Digest')
    end

    it 'is left out for a secret that was read, so that an update keeps the stored one' do
      secrets = [read_secret('jane:pw7'), Permit::ProxyConfigSecret.bearer('********')]
      bodies = secrets.map do |secret|
        server.reply(200, stored)
        permit.proxy_configs.update('p', secret: secret)
        sent
      end

      expect(bodies).to eq([{ 'secret' => 'jane:pw7' }, { 'secret' => '********' }])
    end

    it 'has to be given to create a proxy config with a secret that can be of two kinds' do
      secret = read_secret('jane:pw7')

      expect { create(secret: secret) }.to raise_error(
        ArgumentError, 'The secret was read from a proxy config, and can be a bearer token or a ' \
                       'user name and password. Also set the auth_mechanism of that proxy config.'
      )
      server.reply(200, stored)
      create(secret: secret, auth_mechanism: 'Basic')
      expect(sent).to include('secret' => 'jane:pw7', 'auth_mechanism' => 'Basic')
    end
  end

  describe 'a secret without a credential that was read' do
    ['', ' ', ':', " : \n", {}, { 'X-Key' => 'a-key', 'X-Other' => ' ' }].each do |value|
      it "is not sent for #{value.inspect}" do
        secret = read_secret(value)
        message = 'secret has no credential. For a proxy config without a credential, set secret ' \
                  'and auth_mechanism to nil.'

        expect { create(secret: secret, auth_mechanism: secret.mechanism || 'Basic') }
          .to raise_error(ArgumentError, message)
        expect { permit.proxy_configs.update('p', secret: secret) }
          .to raise_error(ArgumentError, message)
        expect(server.requests.map(&:http_method)).to eq(['GET'])
      end
    end

    it 'is not a user name or a password alone, and not a token of one colon' do
      secrets = [read_secret('jane:'), read_secret(':pw7'), Permit::ProxyConfigSecret.bearer(':')]
      texts = secrets.map do |secret|
        server.reply(200, stored)
        permit.proxy_configs.update('p', secret: secret)
        sent['secret']
      end

      expect(texts).to eq(['jane:', ':pw7', ':'])
    end
  end

  describe 'an error' do
    it 'shows no form of the secret and no long header of a rule' do
      encoded = ['jane:pw7'].pack('m0')
      server.reply(400, { message: "jane:pw7, pw7, #{encoded}, a-long-header, short" })
      error = error_of do
        create(secret: Permit::ProxyConfigSecret.basic('jane', 'pw7'),
               mapping_rules: [rule('X-A': 'a-long-header', 'X-B': 'short')])
      end

      expect(error.detail).to eq('[REDACTED], [REDACTED], [REDACTED], [REDACTED], short')
    end

    it 'does not show a credential whose scheme the server left out' do
      ['Bearer ', 'basic ', 'token  '].each do |scheme|
        secret = Permit::ProxyConfigSecret.headers('Authorization' => "#{scheme}pw7")
        rules = [rule(Authorization: "#{scheme}a-credential")]

        expect(refusal('It refuses pw7.', secret: secret)).to eq('It refuses [REDACTED].')
        expect(refusal('It refuses a-credential.', mapping_rules: rules))
          .to eq('It refuses [REDACTED].')
      end
    end

    it 'stays readable if a rule has a header with an ordinary short text' do
      ['1', 'true', ' ', 'Bearer 1'].each do |value|
        expect(refusal('Field 1 of a rule is true', mapping_rules: [rule('X-A': value)]))
          .to eq('Field 1 of a rule is true')
      end
    end
  end
end
