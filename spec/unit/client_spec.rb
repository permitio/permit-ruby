# frozen_string_literal: true

require 'pp'
require 'support/error_helpers'
require 'support/service_helpers'
require 'support/stored_texts'
require 'support/subprocess'
require 'support/test_logger'
require 'yaml'

RSpec.describe Permit::Client do
  include ErrorHelpers
  include StoredTexts
  include Subprocess

  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }

  # The services, by the names of their methods.
  def services(client)
    names = described_class.public_instance_methods(false).select do |name|
      file = File.expand_path("../../lib/permit/services/#{name}.rb", __dir__)
      File.exist?(file)
    end
    names.to_h { |name| [name, client.public_send(name)] }
  end

  it 'refuses a wrong setting when it is made' do
    expect { described_class.new(api_key: 'a-key', max_retries: -1) }
      .to raise_error(ArgumentError, 'max_retries is -1. Use an Integer from 0.')
    expect { described_class.new(api_key: 'a-key', time_out: 1) }
      .to raise_error(ArgumentError, 'unknown keyword: :time_out')
  end

  it 'has a method for each service, whose class has the same name' do
    found = services(permit).to_h do |name, service|
      [name.to_s.split('_').map(&:capitalize).join, service.class.name.split('::').last]
    end

    expect(found.size).to eq(28)
    expect(found.keys).to eq(found.values)
  end

  it 'can be extended by an application, and its views too' do
    permit = Class.new(described_class) { def jane = users.get('jane') }
                  .new(api_key: 'a-key', api_url: server.url, project: 'p', environment: 'e')
    server.reply(200, jane)

    expect(permit.with_scope('q', 'f').with_timeout(4).jane.key).to eq(jane['key'])
    expect(asked).to eq(['GET /v2/facts/q/f/users/jane'])
  end

  it 'prints its URLs' do
    text = "#<Permit::Client api_url=\"#{server.url}\" pdp_url=\"#{server.url}\">"

    expect([permit.inspect, permit.to_s, permit.pretty_inspect.chomp]).to all eq(text)
  end

  describe 'the API key' do
    let(:key) { 'canary-canary-canary' }
    let(:permit) { client(api_key: key, max_backoff: 0) }

    it 'is in no text about the client or a service' do
      views = [permit, permit.with_scope('p', 'e'), permit.with_timeout(3)]
      [*views, *services(permit).values].each do |object|
        texts = [object.inspect, object.to_s, object.pretty_inspect, JSON.generate(object)]

        expect(texts.join).not_to include('canary')
      end
    end

    it 'is in no copy of the client that a program can store' do
      expect { Marshal.dump(permit) }.to raise_error(TypeError)
      expect(YAML.dump(permit)).not_to include('canary')
    end

    it 'is in no variable of the client or a service, and neither is the environment' do
      [permit, *services(permit).values].each do |object|
        texts = texts_in(object)

        expect(texts).to include('127.0.0.1')
        expect(texts & [key, *ENV.keys]).to eq([])
      end
    end

    it 'is in no object of the SDK that a program can print' do
      server.reply(200, jane)
      client(api_key: 'permit_key_printed').users.get('jane')
      objects = ObjectSpace.each_object(Object).select do |object|
        object.class.name.to_s.start_with?('Permit')
      end
      # What is left of a `new` that raised in another example. No program has such an object.
      objects.reject! do |object|
        (object.is_a?(described_class) || object.is_a?(Permit::Model)) &&
          object.instance_variables.empty?
      end

      expect(objects.size).to be > 20
      expect(objects.map(&:pretty_inspect).grep(/permit_key_printed/)).to eq([])
    end

    it 'is in no error if the server repeats it' do
      errors = [[400, { message: key, id: key, additional_info: { key => [key] } }],
                [422, { detail: [{ loc: [key], msg: key }] }], [200, key]].map do |status, body|
        server.reply(status, body, headers: { 'X-Request-Id' => key })
        error_of { permit.users.get('jane') }
      end

      expect(errors.map { |error| everything_in(error) }.join).not_to include('canary')
    end
  end

  describe 'the logger' do
    let(:logger) { TestLogger.new }
    let(:permit) { client(logger: logger, max_backoff: 0) }

    it 'gets a line for each request, without a key, a query or a body' do
      server.reply(503, { message: 'hidden' })
      server.reply(200, [], headers: { 'X-Hidden' => 'hidden' })
      permit.users.list(search: 'hidden')

      expect(logger.lines.size).to eq(2)
      expect(logger.lines.first)
        .to include('list_users GET /v2/facts/{proj_id}/{env_id}/users: status 503, attempt 1')
      expect(logger.lines.join).not_to match(/hidden|permit_key/)
    end

    it 'changes nothing if it raises' do
      logger = TestLogger.new(failure: IOError)
      server.reply(200, jane)

      expect(client(logger: logger).users.get('jane').key).to eq(jane['key'])
    end
  end

  it 'writes nothing by default' do
    printed = run_ruby(<<~RUBY)
      require 'permit-sdk'
      permit = Permit::Client.new(api_key: 'a-key', api_url: 'http://0.0.0.0:1', max_backoff: 0,
                                  project: 'p', environment: 'e')
      begin
        permit.users.get('jane')
      rescue Permit::ConnectionError
        permit.close
      end
    RUBY

    expect(printed).to eq('')
  end

  describe 'with many threads' do
    # Runs the block in this many threads, and returns the values.
    def in_threads(count) = Array.new(count) { |number| Thread.new { yield(number) } }.map(&:value)

    before do
      server.always do |request|
        next [200, { organization_id: 'o', project_id: 'p', environment_id: 'e' }] if
          request.target.end_with?('/scope')

        [200, jane.merge('key' => "#{request.headers['authorization']} #{request.target}")]
      end
    end

    it 'gives each call its own reply, and asks for the scope once' do
      permit = client(api_key: 'k', project: nil, environment: nil)
      keys = in_threads(32) { |number| permit.users.get("u#{number}").key }

      expect(keys).to eq(Array.new(32) { |number| "Bearer k /v2/facts/p/e/users/u#{number}" })
      expect(asked.count { |line| line.end_with?('/scope') }).to eq(1)
    end

    it 'keeps the keys and the servers of two clients apart' do
      other = stub_server
      other.always { |request| [200, jane.merge('key' => request.headers['authorization'])] }
      clients = [client(api_key: 'first'), client(api_key: 'second', api_url: other.url)]
      in_threads(32) { |number| clients[number % 2].users.get('jane') }
      found = [server, other].map do |one|
        one.requests.map { |request| request.headers['authorization'] }.tally
      end

      expect(found).to eq([{ 'Bearer first' => 16 }, { 'Bearer second' => 16 }])
    end
  end

  it 'works in a process that was forked, and still in the first one' do
    server.always { [200, jane] }
    permit.users.get('jane')
    reader, writer = IO.pipe
    pid = fork do
      writer.write(permit.users.get('jane').key)
      exit!(0)
    end
    writer.close
    Process.wait(pid)

    expect([reader.read, permit.users.get('jane').key]).to eq([jane['key']] * 2)
    expect(server.requests.map(&:connection)).to eq([1, 2, 1])
  end
end
