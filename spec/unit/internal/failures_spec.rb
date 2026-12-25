# frozen_string_literal: true

require 'json'
require 'support/error_helpers'

RSpec.describe 'Permit::Internal::Failures' do
  include ErrorHelpers

  let(:api) { failures('https://api.permit.io/base', pdp: false) }
  let(:pdp) { failures('http://localhost:7766') }
  let(:container) { failures('http://pdp:7000') }
  let(:cloud_pdp) { failures('https://cloudpdp.api.permit.io') }

  def key = 'canary-canary-canary'
  def route = internal('Routes')::USERS_GET

  def failures(url, pdp: true, secrets: [key])
    endpoint = internal('Endpoint').new(url: URI(url), pdp: pdp, connections: nil)
    internal('Failures').new(endpoint, internal('Redactor').new(secrets))
  end

  def reply(status, body = '', headers = {})
    body = JSON.generate(body) unless body.is_a?(String)
    internal('Reply').new(status: status, headers: headers, body: body)
  end

  def lost(reason, text = nil)
    internal('NoReply').new(reason, *text, arrived: false)
  end

  describe '#error_reply' do
    {
      400 => Permit::ApiError, 401 => Permit::UnauthorizedError, 403 => Permit::ForbiddenError,
      404 => Permit::NotFoundError, 408 => Permit::ApiError, 409 => Permit::ConflictError,
      422 => Permit::ValidationError, 429 => Permit::RateLimitedError, 500 => Permit::ServerError,
      503 => Permit::ServerError, 599 => Permit::ServerError, 600 => Permit::ApiError
    }.each do |status, type|
      it "makes a #{type} of status #{status}" do
        error = api.error_reply(route, reply(status))

        expect(error).to be_an_instance_of(type)
        expect(error).to have_attributes(
          message: "get_user: status #{status}.", status: status, operation: 'get_user',
          code: nil, detail: nil, request_id: nil, additional_info: nil
        )
      end
    end

    it 'says what the API says' do
      error = api.error_reply(route, reply(404, { id: 'req-1', title: 'The title',
                                                  error_code: 'NOT_FOUND', message: "No user 'x'",
                                                  additional_info: { deep: [1] } }))

      expect(error).to have_attributes(
        message: "get_user: status 404 NOT_FOUND: No user 'x' (request req-1).",
        code: 'NOT_FOUND', detail: "No user 'x'", request_id: 'req-1',
        additional_info: { 'deep' => [1] }
      )
    end

    it 'takes the title if there is no message, and the ID from the header' do
      error = api.error_reply(route, reply(502, { title: 'T.' }, { 'x-request-id' => 'req-2' }))

      expect(error).to have_attributes(detail: 'T.', request_id: 'req-2',
                                       message: 'get_user: status 502: T. (request req-2).')
    end

    it 'names the fields of a validation error' do
      error = api.error_reply(route, reply(422, { detail: [
                                             { loc: %w[body email], msg: 'bad', type: 'value' },
                                             { msg: "too\nlong" }
                                           ] }))

      expect(error.message).to eq('get_user: status 422: body.email: bad; too long.')
      expect(error.errors).to eq([Permit::FieldError.new('body.email', 'bad', 'value'),
                                  Permit::FieldError.new('', 'too long', nil)])
      expect(error.errors).to be_frozen
    end

    it 'names at most ten fields, and gives all of them' do
      field = { loc: ['a'], msg: 'bad' }
      ten, twelve = [10, 12].map do |count|
        api.error_reply(route, reply(422, { detail: [field] * count }))
      end

      expect(ten.message).to end_with('a: bad.')
      expect(ten.message).not_to include('more')
      expect(twelve.message).to end_with('; and 2 more.')
      expect(twelve.errors.size).to eq(12)
    end

    it 'gives the wait that a server asks for' do
      waits = ['7', 'soon', nil].map do |text|
        api.error_reply(route, reply(429, '', { 'retry-after' => text }.compact)).retry_after
      end

      expect(waits).to eq([7, nil, nil])
    end
  end

  describe 'the hint of an error reply' do
    it 'doubts the API URL if the API can mean an unknown path' do
      not_found = { detail: 'Not Found' }

      expect(api.error_reply(route, reply(404, not_found)).message)
        .to eq('get_user: status 404: Not Found. If the object exists, check the API URL: the ' \
               'API answers an unknown path like this too.')
      expect(pdp.error_reply(route, reply(404, not_found)).message).not_to include('API URL')
      expect(api.error_reply(route, reply(400, not_found)).message).not_to include('API URL')
    end

    ['', '<html>Not Found</html>', { detail: 'Task not found' },
     { error_code: 'NOT_FOUND', message: 'Not Found' },
     { id: 'req-1', message: 'Not Found' }].each do |body|
      it "does not doubt the API URL after #{body}" do
        expect(api.error_reply(route, reply(404, body)).message).not_to include('API URL')
      end
    end

    it 'says that a PDP container can have another key' do
      [401, 403].each do |status|
        messages = [api, pdp, container, cloud_pdp].map do |server|
          server.error_reply(route, reply(status)).message
                .delete_prefix("get_user: status #{status}.")
        end
        same_key = ' Check that the PDP runs with the same API key as this client.'

        expect(messages).to eq(['', same_key, same_key, ' Check the API key.'])
      end
    end

    it 'says that a change did not reach the PDP' do
      expect(pdp.error_reply(route, reply(424)).message)
        .to eq('get_user: status 424. Permit made the change, and it did not reach the PDP ' \
               'within the wait.')
    end

    it 'names the calls that only the container serves' do
      url_check, in_all, one = %i[PERMIT_CHECK_URL PERMIT_CHECK_IN_ALL_TENANTS PERMIT_CHECK]
                               .map { |name| internal('Routes').const_get(name) }
      only = 'Only the PDP container serves this call. The cloud PDP does not.'

      expect(pdp.error_reply(url_check, reply(405)).message).to end_with(". #{only}")
      expect(pdp.error_reply(url_check, reply(404, { detail: 'x' })).message).not_to include(only)
      expect(pdp.error_reply(in_all, reply(404)).message)
        .to end_with("#{only} There, get_user_permissions without tenants returns the " \
                     'permissions of the user in every tenant.')
      expect(pdp.error_reply(one, reply(404)).message).to end_with('status 404.')
    end
  end

  describe '#no_reply' do
    def message(server, reason, text = nil)
      server.no_reply(route, lost(reason, text), 1.5).message
    end

    it 'names the server and why there is no reply' do
      error = api.no_reply(route, lost(:lost, "Errno::X: is\ndown"), 1.5)

      expect(error).to be_an_instance_of(Permit::ConnectionError)
      expect(error).to have_attributes(
        operation: 'get_user',
        message: 'get_user: no reply from the Permit API at https://api.permit.io (Errno::X: is ' \
                 'down). Check the API URL, and that this machine can reach it.'
      )
    end

    it 'names the time limit' do
      error = api.no_reply(route, lost(:timeout), 1.5)

      expect(error).to be_an_instance_of(Permit::TimeoutError)
      expect(error.message).to eq(
        'get_user: no complete reply from the Permit API at https://api.permit.io within 1.5 s. ' \
        'Check the API URL, and that this machine can reach it.'
      )
    end

    it 'says what to check for each kind of PDP' do
      hints = [pdp, container, cloud_pdp].map do |server|
        message(server, :lost, 'gone')[/\(gone\)\. (.*)/, 1]
      end

      expect(hints).to eq(
        ['Check that the PDP is running, and that the PDP URL is right. Inside a container, ' \
         'localhost is that container and not its host.',
         'Check that the PDP is running, and that the PDP URL is right.',
         'Check that this machine can reach it.']
      )
    end

    {
      closed: 'get_user: the client was closed during the call.',
      proxy_setting: 'get_user: the proxy in the environment (https_proxy) is not a valid http ' \
                     'URL.',
      proxy_password: 'get_user: no reply from the PDP at http://pdp:7000, because the proxy ' \
                      'refused its user and password.'
    }.each do |reason, text|
      it "explains the reason #{reason}" do
        expect(container.no_reply(route, lost(reason), 1.5)).to be_a(Permit::ConnectionError)
        expect(message(container, reason)).to eq(text)
      end
    end

    it 'takes a reply that is too large for an unexpected one' do
      head = reply(200, '', { 'x-request-id' => 'r-1' })
      large = internal('NoReply').new(:too_large, arrived: true, reply: head)
      error = pdp.no_reply(route, large, 1.5)

      expect(error).to be_an_instance_of(Permit::UnexpectedResponseError)
      expect(error).to have_attributes(
        status: 200, request_id: 'r-1',
        message: 'get_user: unexpected reply with status 200 from the PDP at ' \
                 'http://localhost:7766: the body is larger than 64 MiB.'
      )
    end
  end

  it 'says what is wrong with an unexpected reply' do
    error = api.unexpected(route, reply(302, 'x', { 'x-request-id' => 'req-3' }), 'a redirect')

    expect(error).to be_an_instance_of(Permit::UnexpectedResponseError)
    expect(error).to have_attributes(
      status: 302, request_id: 'req-3', operation: 'get_user',
      message: 'get_user: unexpected reply with status 302 from the Permit API at ' \
               'https://api.permit.io: a redirect.'
    )
  end

  describe 'a server that repeats the credentials' do
    def bodies
      field = { loc: [key], msg: key, type: key, input: key }
      [{ id: key, title: key, error_code: key, message: key,
         additional_info: { key => [key, { a: "x #{key}" }] } },
       { key => key, detail: [field] },
       { detail: { token: key, errors: { "error-#{key}": field } } }, key]
    end

    [400, 401, 403, 404, 409, 422, 429, 500].each do |status|
      it "gives an error without them for status #{status}" do
        bodies.each do |body|
          error = pdp.error_reply(route, reply(status, body, { 'x-request-id' => key,
                                                               'retry-after' => key }))
          expect(everything_in(error)).not_to include('canary')
        end
      end
    end

    it 'gives an error without them if there is no complete or no right reply' do
      errors = [pdp.no_reply(route, lost(:lost, "bad header: Bearer #{key}"), 1),
                pdp.unexpected(route, reply(200, key, { 'x-request-id' => key }), "at #{key}")]

      errors.each { |error| expect(everything_in(error)).not_to include('canary') }
    end
  end
end
