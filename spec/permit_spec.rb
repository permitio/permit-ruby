# frozen_string_literal: true

require 'stringio'
require 'webrick'

# A loopback HTTP service also accepts PATCH, which WEBrick's mount_proc does not route.
class PermitTestService < WEBrick::HTTPServlet::AbstractServlet
  def service(request, response)
    @options.first.call(request, response)
  end
end

RSpec.describe Permit do
  subject(:permit) { described_class.new('example', "#{url}/", url) }

  let(:url) { "http://127.0.0.1:#{server.config.fetch(:Port)}" }
  let(:server) do
    WEBrick::HTTPServer.new(
      BindAddress: '127.0.0.1', Port: 0, AccessLog: [], Logger: WEBrick::Log.new(File::NULL)
    )
  end
  let(:requests) { [] }
  let(:responses) { [] }

  around do |example|
    server.mount('/', PermitTestService, method(:respond))
    started = Queue.new
    server.config[:StartCallback] = proc { started.push(true) }
    thread = Thread.new { server.start }
    raise 'Loopback server startup timed out' unless started.pop(timeout: 5)

    example.run
  ensure
    server.shutdown
    thread&.join
  end

  def respond(request, response)
    body = JSON.parse(request.body, symbolize_names: true) if request.body
    requests << [request.request_method, request.path, request['Authorization'], body]
    response.status, payload = responses.shift || [500, {}]
    response['Content-Type'] = 'application/json'
    response.body = JSON.generate(payload)
  end

  it 'sends an authorization decision with a token and the complete resource key' do
    responses << [200, { allow: true }]
    expect(permit.check('alex', 'view', 'document:project:1', source: 'api')).to be(true)
    expect(requests).to eq([['POST', '/allowed', 'Bearer example', {
                             user: { key: 'alex' }, action: 'view',
                             resource: { type: 'document', key: 'project:1', tenant: 'default' },
                             context: { source: 'api' }
                           }]])
  end

  it 'grants access only for an explicit boolean true' do
    [false, nil, 'false', 'true', 1].each do |allow|
      responses << [200, { allow: allow }]
      expect(permit.check({ key: 'alex' }, 'view', { type: 'invoice' })).to be(false)
    end
  end

  it 'raises on PDP failures without returning a successful decision or logging its body' do
    responses << [503, { allow: true }]
    expect { permit.check('alex', 'view', 'report') }.to raise_error(RuntimeError, /HTTP 503/)
  end

  it 'keeps the credentials of two clients separate across scope and user requests' do
    second = described_class.new('second', url, url)
    [permit, second].each do |client|
      responses.push([200, { project_id: 'p', environment_id: 'e' }], [200, { key: 'alex' }])
      expect(client.api.users.get('alex').key).to eq('alex')
      expect(client.inspect).not_to include(client.config.token)
    end
    expect(requests.map { |entry| entry[2] }).to eq(
      ['Bearer example', 'Bearer example', 'Bearer second', 'Bearer second']
    )
  end

  it 'uses one scoped API client for tenants, resources and Elements' do
    responses.push(
      [200, { project_id: 'p', environment_id: 'e' }],
      [200, { key: 'tenant' }], [200, { key: 'document' }], [200, { token: 'ok' }]
    )
    expect(permit.api.tenants.get('tenant').key).to eq('tenant')
    expect(permit.api.resources.get('document').key).to eq('document')
    expect(permit.elements.login_as('alex', 'tenant').token).to eq('ok')
    expect(requests.map { |entry| entry[1] }).to eq(
      %w[/v2/api-key/scope /v2/facts/p/e/tenants/tenant /v2/schema/p/e/resources/document
         /v2/auth/elements_login_as]
    )
  end

  it 'omits credentials and response data from debug logs' do
    output = StringIO.new
    settings = permit.api.client.config
    settings.logger = Logger.new(output)
    settings.debugging = true
    responses << [200, { token: 'private response' }]
    permit.elements.login_as('alex', 'tenant')
    expect(output.string).to include('200')
    expect(output.string).not_to include('private response')
    expect(output.string).not_to include('Bearer example')
  end

  it 'creates a missing user without deleting keys from the supplied input' do
    user = { 'key' => 'alex', 'first_name' => 'Alex' }.freeze
    responses.push([200, { project_id: 'p', environment_id: 'e' }], [404, {}], [200, user])
    expect(permit.sync_user(user).key).to eq('alex')
    expect(requests.last).to eq(
      ['POST', '/v2/facts/p/e/users', 'Bearer example', { key: 'alex', first_name: 'Alex' }]
    )
  end

  it 'updates only supplied fields when a user already exists' do
    user = OpenapiClient::UserCreate.new(key: 'alex', first_name: 'Alex')
    responses.push([200, { project_id: 'p', environment_id: 'e' }], [200, {}], [200, {}])
    permit.sync_user(user)
    expect(requests.last).to eq(
      ['PATCH', '/v2/facts/p/e/users/alex', 'Bearer example', { first_name: 'Alex' }]
    )
  end

  it 'preserves API errors other than 404 without replaying credentials in the error' do
    responses.push([200, { project_id: 'p', environment_id: 'e' }], [403, { detail: 'redact' }])
    expect { permit.sync_user(key: 'alex') }.to raise_error(OpenapiClient::ApiError) do |error|
      expect(error.code).to eq(403)
      expect(error.message).not_to include('redact')
    end
    expect(requests.length).to eq(2)
  end

  it 'validates user inputs before connecting' do
    expect { permit.sync_user('alex') }.to raise_error(KeyError)
    expect { permit.sync_user({}) }.to raise_error(KeyError)
    expect(requests).to be_empty
  end

  it 'rejects unsupported API transports' do
    expect { described_class.new('example', url, 'file:///tmp') }.to raise_error(ArgumentError)
  end
end
