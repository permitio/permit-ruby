# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe Permit::Services::Elements do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:token) { 'user-token-0123456789' }

  describe '#login_as' do
    it 'gives the token with which the other methods act as the user' do
      server.reply(200, reply_for('elements.loginAs/all'))
      server.reply(200, reply_for('elements.getAccessRequest/all'))
      login = permit.elements.login_as(user: 'jane', tenant: 'acme')
      permit.elements.get_access_request('c', 'r', elements_token: login.elements_token)

      expect(server.requests.map { |request| request.headers['authorization'] })
        .to eq(['Bearer permit_key_of_a_spec', 'Bearer login-token-0123456789'])
    end

    it 'does not ask for the scope, because the API takes that of the key' do
      server.reply(200, reply_for('elements.loginAs/all'))
      client(project: nil, environment: nil).elements.login_as(user: 'jane', tenant: 'acme')

      expect(asked).to eq(['POST /v2/auth/elements_login_as'])
    end

    it 'returns a login that the API refused, which has no token' do
      server.reply(200, { redirect_url: 'https://embed.example/error', error: 'no such user',
                          error_code: 404, token: nil, element_bearer_token: nil })

      expect(permit.elements.login_as(user: 'nobody', tenant: 'acme'))
        .to have_attributes(error: 'no such user', error_code: 404, token: nil, elements_token: nil)
    end

    it 'refuses a login without a user or a tenant' do
      { { user: nil, tenant: 'acme' } => 'user is nil. Use a String.',
        { user: 'jane', tenant: ' ' } =>
          'tenant is blank. It needs a value.' }.each do |who, message|
        expect { permit.elements.login_as(**who) }.to raise_error(ArgumentError, message)
      end
      expect(server.requests).to be_empty
    end
  end

  describe 'a method that acts as the logged-in user' do
    # Each method that takes a token, with a text for each other argument that it needs.
    let(:calls) do
      described_class.public_instance_methods(false).filter_map do |name|
        method = permit.elements.method(name)
        next unless method.parameters.include?(%i[keyreq elements_token])

        keys = method.parameters.filter_map { |kind, _| 'a' if kind == :req }
        ->(value) { method.call(*keys, elements_token: value) }
      end
    end

    it 'does not use the API key if there is no token', :unhooked do
      errors = calls.map { |call| error_of { call.call(nil) } }

      expect(errors.map(&:message)).to eq(['elements_token is nil. Use a String.'] * 15)
      expect(server.requests).to be_empty
    end

    it 'keeps the token out of an error' do
      server.reply(403, { message: "Bad token #{token}" })
      server.reply(200, "<html>#{token}</html>")
      errors = [token, Permit::Secret.new(token), "#{token}\n"].map do |value|
        error_of { permit.elements.get_access_request('c', 'r', elements_token: value) }
      end

      expect(errors.map(&:class))
        .to eq([Permit::ForbiddenError, Permit::UnexpectedResponseError, ArgumentError])
      expect(errors.map { |error| everything_in(error) }.grep(/user-token/)).to eq([])
    end
  end

  describe '#approve_access_request' do
    it 'refuses another role than that of the request' do
      expect do
        permit.elements.approve_access_request('c', 'r', elements_token: token, role: 'admin')
      end.to raise_error(ArgumentError, /\Areview has a role, .*update_access_request_reviewer\.\z/)
      expect(server.requests).to be_empty
    end
  end

  describe '#list_operation_approvals' do
    it 'gives the total count, because a page can be empty before the last one' do
      server.reply(200, { data: [], total_count: 31, page_count: 2 })
      page = permit.elements.list_operation_approvals('c', elements_token: token, per_page: 30)

      expect(page).to have_attributes(items: [], page: 1, total_count: 31)
    end
  end
end
