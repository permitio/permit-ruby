# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe 'Permit::Internal::Caller' do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }
  let(:scope) { { organization_id: 'acme', project_id: 'p-1', environment_id: 'e-1' } }

  describe 'a request' do
    it 'has the key, the names of the SDK and no body' do
      server.reply(200, jane)
      permit.users.get('jane')

      expect(server.requests.last).to have_attributes(http_method: 'GET', body: '')
      expect(server.requests.last.headers).to include(
        'authorization' => 'Bearer permit_key_of_a_spec', 'accept' => 'application/json',
        'accept-encoding' => 'identity', 'x-permit-sdk-language' => 'ruby',
        'x-permit-sdk-version' => "ruby:#{Permit::VERSION}",
        'user-agent' => "permit-ruby/#{Permit::VERSION} (Ruby #{RUBY_VERSION})"
      )
      expect(server.requests.last.headers).not_to include('content-type')
    end

    it 'has a JSON body' do
      server.reply(200, jane)
      permit.users.create(key: 'jané')

      expect(server.requests.last.headers).to include('content-type' => 'application/json')
      expect(sent).to eq('key' => 'jané')
    end

    it 'keeps the path of the URL, and encodes a key' do
      server.reply(200, jane)
      client(api_url: "#{server.url}/base/").users.get('a b@c')

      expect(asked).to eq(['GET /base/v2/facts/default/dev/users/a%20b%40c'])
    end
  end

  describe 'the reply' do
    {
      'nothing' => ['', 'the body is empty'],
      'no JSON' => ['<html>canary', 'the body is not JSON'],
      'another type' => ['["canary"]', 'the reply is an Array'],
      'another type in a field' => ['{"key": 5}', 'the reply.']
    }.each do |what, (body, why)|
      it "raises if it has #{what}" do
        server.reply(200, body, headers: { 'X-Request-Id' => 'req-1' })

        expect { permit.users.get('jane') }
          .to raise_error(Permit::UnexpectedResponseError, /\Aget_user: .*#{why}/) do |error|
            expect(error).to have_attributes(status: 200, request_id: 'req-1', cause: nil)
            expect(everything_in(error)).not_to include('canary')
          end
      end
    end

    it 'raises for a redirect, and does not follow it' do
      other = stub_server
      server.reply(302, '', headers: { 'Location' => other.url })

      expect { permit.users.get('jane') }.to raise_error(
        Permit::UnexpectedResponseError,
        "get_user: unexpected reply with status 302 from the Permit API at #{server.url}: it is " \
        'neither a success nor an error.'
      )
      expect(other.requests).to be_empty
    end

    it 'is not read if the call returns nothing' do
      server.reply(200, 'anything')

      expect(permit.roles.delete('admin')).to be_nil
    end
  end

  describe 'a page' do
    let(:role) { reply_for('roles.get/all') }

    it 'has the rows and the numbers of the reply' do
      server.reply(200, { data: [role], total_count: 31, page_count: 4 })
      page = permit.roles.list(page: 3, per_page: 10)

      expect(asked).to eq(['GET /v2/schema/default/dev/roles?page=3&per_page=10'])
      expect(page).to have_attributes(page: 3, total_count: 31, page_count: 4)
      expect(page.items.map(&:key)).to eq([role['key']])
    end

    it 'has no numbers if the reply has none' do
      server.reply(200, [role])

      expect(permit.roles.list).to have_attributes(total_count: nil, page_count: nil)
    end

    [-1, '1', 1.5].each do |count|
      it "raises for the number #{count.inspect}" do
        server.reply(200, { data: [], total_count: count })

        expect { permit.roles.list }.to raise_error(
          Permit::UnexpectedResponseError, /: total_count is no whole number from 0\.\z/
        )
      end
    end
  end

  describe 'sending a request again' do
    let(:permit) { client(max_backoff: 0) }

    it 'happens after a failure of the server and after a lost connection' do
      server.reply(503)
      server.drop
      server.reply(429)
      server.reply(200, jane)

      expect(permit.users.get('jane').key).to eq(jane['key'])
      expect(asked.uniq.size).to eq(1)
    end

    it 'ends after max_retries further requests' do
      4.times { server.reply(503) }

      expect { permit.users.get('jane') }.to raise_error(Permit::ServerError)
      expect(asked.size).to eq(4)
    end

    it 'can be turned off' do
      server.reply(503)

      expect { client(max_retries: 0).users.get('jane') }.to raise_error(Permit::ServerError)
    end

    it 'happens for a creation only if the server refused to start' do
      server.reply(429)
      server.reply(503)

      expect { permit.users.create(key: 'jane') }.to raise_error(Permit::ServerError)
      expect(asked.size).to eq(2)
    end

    it 'does not happen for a creation whose connection broke' do
      server.drop

      expect { permit.users.create(key: 'jane') }
        .to raise_error(Permit::ConnectionError) { |error| expect(error.cause).to be_nil }
    end

    it 'does not happen after another error or a reply that cannot be read' do
      server.reply(400)
      server.reply(200, '')

      expect { permit.users.get('jane') }.to raise_error(Permit::ApiError)
      expect { permit.users.get('jane') }.to raise_error(Permit::UnexpectedResponseError)
    end

    it 'happens after a conflict only if an earlier request can be the reason' do
      server.reply(409)
      expect { permit.roles.delete('admin') }.to raise_error(Permit::ConflictError)

      [429, 409].each { |status| server.reply(status) }
      expect { permit.roles.delete('admin') }.to raise_error(Permit::ConflictError)

      [503, 409, 204].each { |status| server.reply(status) }
      expect(permit.roles.delete('admin')).to be_nil
    end
  end

  describe 'a delete that finds nothing' do
    let(:permit) { client(max_backoff: 0) }
    let(:gone) { { error_code: 'NOT_FOUND' } }

    it 'succeeds if an earlier request can have deleted the object' do
      [503, :lost].each do |first|
        first == :lost ? server.cut : server.reply(first)
        server.reply(404, gone)

        expect(permit.roles.delete('admin')).to be_nil
      end
    end

    it 'succeeds if that was not the last request before it' do
      [503, 429].each { |status| server.reply(status) }
      server.reply(404, gone)

      expect(permit.roles.delete('admin')).to be_nil
    end

    it 'succeeds if the API says that the user is not in the tenant any more' do
      server.reply(503)
      server.reply(404, { detail: "No such user found under tenant 'acme'" })

      expect(permit.tenants.remove_user('acme', 'jane')).to be_nil
    end

    it 'succeeds if the additional info of the reply is not valid' do
      server.reply(503)
      server.reply(404, '{"error_code": "NOT_FOUND", "additional_info": 1e999}')

      expect(permit.roles.delete('admin')).to be_nil
    end

    it 'raises if no earlier request can have done it' do
      server.reply(404, gone)
      expect { permit.roles.delete('admin') }.to raise_error(Permit::NotFoundError)

      server.reply(429)
      server.reply(404, gone)
      expect { permit.roles.delete('admin') }.to raise_error(Permit::NotFoundError)
    end

    it 'raises if something else is missing' do
      [{ error_code: 'OTHER' }, { detail: 'Not Found' }, ''].each do |body|
        server.reply(503)
        server.reply(404, body)

        expect { permit.roles.delete('admin') }.to raise_error(Permit::NotFoundError)
      end
    end

    it 'raises for a call with a body, which can name something that is missing' do
      server.reply(503)
      server.reply(404, gone)

      expect { permit.users.unassign_role('jane', role: 'admin', tenant: 'acme') }
        .to raise_error(Permit::NotFoundError)
    end

    it 'raises for a call that is no delete' do
      server.reply(503)
      server.reply(404, gone)

      expect { permit.users.get('jane') }.to raise_error(Permit::NotFoundError)
    end
  end

  describe 'the wait between two requests' do
    let(:waits) { [] }

    # A caller whose waits are only written down.
    def caller_with(max_backoff: 5, limit: 100.0)
      config = instance_double(
        internal('Config'), api_key: Permit::Secret.new('a-key'), max_retries: 40,
                            max_backoff: max_backoff, log: internal('Log').new(nil)
      )
      url = URI(server.url)
      endpoint = internal('Endpoint').new(url: url, pdp: false,
                                          connections: internal('Connections').new(url))
      gate = instance_double(internal('Gate'), check: nil, closed?: false)
      allow(gate).to receive(:sleep) { |seconds| waits << seconds }
      internal('Caller').new(config, endpoint, fixed_scope, gate, limit)
    end

    def fixed_scope = internal('ScopeSource').new(Permit::Scope.new('p', 'e'))

    def delete_role(caller)
      call = internal('Call').new(route: internal('Routes')::ROLES_DELETE,
                                  keys: { role_id: 'admin' })
      caller.none(call)
    end

    it 'is random, grows up to max_backoff, and never above it' do
      40.times { server.reply(503) }
      server.reply(204)
      delete_role(caller_with(max_backoff: 1))
      limits = [0.2, 0.4, 0.8] + ([1] * 37)

      expect(waits.zip(limits)).to all(satisfy { |wait, limit| wait.between?(0, limit) })
      expect(waits.uniq.size).to be > 30
      expect(waits.max).to be > 0.5
    end

    it 'is what the server asks for, up to a minute' do
      %w[7 60].each { |seconds| server.reply(429, '', headers: { 'Retry-After' => seconds }) }
      server.reply(503, '', headers: { 'Retry-After' => '0' })
      server.reply(204)
      delete_role(caller_with)

      expect(waits).to eq([7, 60, 0])
    end

    it 'does not begin if it is longer than a minute' do
      server.reply(429, '', headers: { 'Retry-After' => '61' })

      expect { delete_role(caller_with) }
        .to raise_error(Permit::RateLimitedError) { |error| expect(error.retry_after).to eq(61) }
      expect(waits).to be_empty
    end

    it 'does not begin if the call has less time' do
      server.reply(503, '', headers: { 'Retry-After' => '5' })

      expect { delete_role(caller_with(limit: 4.0)) }.to raise_error(Permit::ServerError)
      expect(waits).to be_empty
    end
  end

  describe 'the time limit' do
    it 'ends a call without a reply' do
      server.stall(5)

      expect { permit.with_timeout(0.2).users.get('jane') }.to raise_error(
        Permit::TimeoutError, "get_user: no complete reply from the Permit API at #{server.url} " \
                              'within 0.2 s. Check the API URL, and that this machine can reach it.'
      )
    end

    it 'counts for the lookup of the scope and all requests together' do
      slow_replies(14.5, [200, scope], [503])
      server.stall(5) # The last request has the second that is left.
      permit = client(project: nil, environment: nil, max_backoff: 0, timeout: 30)

      expect { permit.users.get('jane') }.to raise_error(Permit::TimeoutError, /\Aget_user: /)
      expect(asked.size).to eq(3)
    end
  end

  describe 'the scope' do
    let(:permit) { client(project: nil, environment: nil) }

    it 'is that of the API key, and is looked up once' do
      server.reply(200, scope)
      2.times { server.reply(200, jane) }
      2.times { permit.users.get('jane') }
      user = '/v2/facts/p-1/e-1/users/jane'

      expect(asked).to eq(['GET /v2/api-key/scope', "GET #{user}", "GET #{user}"])
    end

    it 'is not looked up if the call does not need it' do
      server.reply(200, [])
      server.reply(204)
      permit.projects.list
      permit.environments.delete('p', 'e')

      expect(asked).to eq(['GET /v2/projects?page=1', 'DELETE /v2/projects/p/envs/e'])
    end

    it 'can be too wide for a call' do
      server.reply(200, scope.merge(environment_id: nil))

      expect { permit.users.get('jane') }
        .to raise_error(Permit::StateError, 'The scope of this client has no environment.')
    end

    it 'raises the error of the lookup, and asks again the next time' do
      server.reply(401)
      server.reply(200, scope)
      server.reply(200, jane)

      expect { permit.users.get('jane') }
        .to raise_error(Permit::UnauthorizedError) { |e| expect(e.operation).to eq('get_api_key_scope') }
      expect(permit.users.get('jane').key).to eq(jane['key'])
    end

    it 'names the lookup if the time is over while another call asks' do
      short = permit.with_timeout(0.2)
      error = nil
      server.answer do |socket|
        error = error_of { short.roles.delete('admin') }
        socket.write(StubServer.http(200, scope))
      end
      server.reply(204)
      permit.roles.delete('admin')

      expect(error).to be_a(Permit::TimeoutError).and have_attributes(
        operation: 'get_api_key_scope', message: / within 0\.2 s\./
      )
    end

    describe 'for two calls, if the API asks for a second of patience' do
      let(:short) { permit.with_timeout(0.5) }

      # Makes a call of each client. The second waits for the lookup of the first.
      def results_of(first, second)
        waiting = nil
        server.answer do |socket|
          waiting = Thread.new { result_of(second) }
          sleep(0.01) until waiting.stop?
          socket.write(StubServer.http(429, '', headers: { 'Retry-After' => '1' }))
        end
        yield if block_given?
        [result_of(first), waiting.value]
      end

      def result_of(client)
        client.roles.delete('admin')
      rescue Permit::RateLimitedError => e
        e
      end

      it 'is asked for again by the call that has the time' do
        results = results_of(short, permit) do
          server.reply(200, scope)
          server.reply(204)
        end

        expect(results).to match([be_a(Permit::RateLimitedError), nil])
      end

      it 'is not asked for again if neither has the time' do
        expect(results_of(short, short)).to all be_a(Permit::RateLimitedError)
        expect(asked.size).to eq(1)
      end
    end

    it 'raises for a scope without an organization' do
      server.reply(200, scope.except(:organization_id))

      expect { permit.users.get('jane') }.to raise_error(
        Permit::UnexpectedResponseError, /: the reply\.organization_id /
      )
    end

    it 'is not looked up for a key that is not valid' do
      expect { permit.users.get(' ') }
        .to raise_error(ArgumentError, 'user_id is blank. It needs a value.')
    end
  end
end
