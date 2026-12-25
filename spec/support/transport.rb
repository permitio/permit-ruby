# frozen_string_literal: true

require_relative '../../lib/permit/internal/connections'
require_relative 'stub_server'

# Sends requests through the connections of the SDK, without a client.
RSpec.shared_context 'with connections' do
  include_context 'with stub servers'

  let(:server) { stub_server }
  let(:connections) { connect(server.url) }

  # The environment is empty, so a proxy of this machine changes nothing.
  def connect(url, env: {}, **) = internal('Connections').new(URI(url), env: env, **)

  def request(http_method = 'GET', target = '/', headers: {}, body: nil)
    headers = { 'Authorization' => 'Bearer a-hidden-key', 'Accept-Encoding' => 'identity' }
              .merge(headers)
    internal('Request').new(http_method: http_method, target: target, headers: headers, body: body)
  end

  def within(seconds) = internal('Deadline').new(seconds)

  # Sends one request, and returns its reply.
  def send_one(http_method = 'GET', target = '/', on: connections, seconds: 5, **)
    on.exchange(request(http_method, target, **), within(seconds))
  end

  def raise_no_reply(reason, text = //, arrived:)
    raise_error(internal('NoReply'), text) do |error|
      expect(error).to have_attributes(reason: reason, arrived: arrived, cause: nil)
    end
  end

  # Waits until the block returns true. Fails if that takes long.
  def wait_until
    limit = within(2)
    until yield
      raise 'nothing changed' if limit.passed?

      sleep(0.01)
    end
  end

  # Runs the block ten times with the URL of a server that never says anything. Each time has to end
  # at the time limit. Returns how many connections to that server are still open then. The garbage
  # collector closes them too, but nobody knows when, so it does not run meanwhile.
  def left_open(scheme)
    silent = TCPServer.new('127.0.0.1', 0)
    GC.disable
    10.times do
      expect { yield "#{scheme}://localhost:#{silent.addr[1]}" }
        .to raise_no_reply(:timeout, arrived: false)
    end
    accepted(silent).count { |socket| open?(socket) }
  ensure
    GC.enable
    silent&.close
  end

  def accepted(server)
    sockets = []
    while (socket = server.accept_nonblock(exception: false)) != :wait_readable
      sockets << socket
    end
    raise 'nobody connected' if sockets.empty?

    sockets
  end

  # Whether the other side did not close the connection.
  def open?(socket)
    socket.timeout = 1
    socket.read # Up to the end.
    false
  rescue IO::TimeoutError
    true
  end

  # How many seconds the block takes.
  def seconds
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end
end
