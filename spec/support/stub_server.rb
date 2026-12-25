# frozen_string_literal: true

require 'json'
require 'openssl'
require 'socket'

# An HTTP server on a free port of this machine. An example plans its answers, and each one is for
# one request, in the order of the plan:
#
#   server.reply(503)
#   server.reply(200, { key: 'jane' })
#
# It fails the example for a request without an answer, and for an answer that nobody asked for.
class StubServer
  # One request. The names of the headers are in small letters. `connection` is the number of the
  # connection that it came on, from 1.
  Request = Data.define(:http_method, :target, :headers, :body, :connection)

  # Seconds after which a read ends, so that a mistake does not stop the run.
  PATIENCE = 5

  # The bytes of a reply. A body that is no text is written as JSON.
  def self.http(status, body = nil, headers: {})
    body = JSON.generate(body) unless body.nil? || body.is_a?(String)
    all = { 'Content-Length' => body.to_s.bytesize }.merge(headers)
    lines = all.map { |name, value| "#{name}: #{value}\r\n" }
    "HTTP/1.1 #{status} Planned\r\n#{lines.join}\r\n#{body}".b
  end

  attr_reader :port

  # With `tls`, an `OpenSSL::SSL::SSLContext`, it speaks HTTPS.
  def initialize(tls: nil)
    @tls = tls
    @server = TCPServer.new('127.0.0.1', 0)
    @port = @server.addr[1]
    @lock = Mutex.new
    @plan = []
    @requests = []
    @problems = []
    @connections = []
    @thread = Thread.new { accept }
  end

  def url(host = '127.0.0.1') = "#{@tls ? 'https' : 'http'}://#{host}:#{port}"

  # The requests so far.
  def requests = @lock.synchronize { @requests.dup }

  # How many connections are open.
  def connected = @lock.synchronize { @connections.count(&:alive?) }

  # Answers with this status, body and headers, after `delay` seconds.
  def reply(status, body = nil, headers: {}, delay: 0)
    answer do |socket|
      sleep(delay)
      socket.write(self.class.http(status, body, headers: headers))
    end
  end

  # Answers all requests that have no answer of their own. The block gets the request, and returns
  # the status and the body.
  def always
    @always = ->(socket, request) { socket.write(self.class.http(*yield(request))) }
  end

  # Closes the connection without an answer.
  def drop = answer { :close }

  # Closes the connection in the middle of the body.
  def cut(status = 200, body = '{"allow":')
    headers = { 'Content-Length' => body.bytesize + 20 }
    answer do |socket|
      socket.write(self.class.http(status, body, headers: headers))
      :close
    end
  end

  # Sends these bytes, and then nothing for so many seconds.
  def stall(seconds, bytes = '')
    answer do |socket|
      socket.write(bytes)
      sleep(seconds)
      :close
    end
  end

  # Sends the start of a reply that stops in the middle of a chunk.
  def stall_in_chunk
    stall(PATIENCE, "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n64\r\nabc")
  end

  # Sends these bytes one at a time.
  def drip(bytes, every:)
    answer do |socket|
      bytes.each_char do |byte|
        socket.write(byte)
        sleep(every)
      end
    end
  end

  # Sends more bytes behind a good reply.
  def extra(bytes, body = nil)
    answer { |socket| socket.write(self.class.http(200, body) + bytes) }
  end

  # Answers with a block that gets the socket and the request. It returns `:close` to end the
  # connection.
  def answer(&block) = @lock.synchronize { @plan << block }

  # Ends all connections.
  def stop
    @server.close
    @thread.kill.join
    @lock.synchronize { @connections.dup }.each { |connection| connection.kill.join }
  end

  # Fails if the plan and the requests did not match.
  def verify
    problems = @lock.synchronize { @problems.dup }
    problems << "#{@plan.size} planned answers were not asked for" unless @plan.empty?
    raise "stub server: #{problems.join('; ')}" unless problems.empty?
  end

  private

  def accept
    loop do
      socket = @server.accept
      @lock.synchronize do
        number = @connections.size + 1
        @connections << Thread.new { serve(socket, number) }
      end
    end
  rescue IOError
    nil # The example is over.
  end

  def serve(socket, number)
    socket.timeout = PATIENCE
    stream = @tls ? secure(socket) : socket
    while (request = read(stream, number))
      break if next_answer(request).call(stream, request) == :close
    end
  rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
    nil # The client closed the connection, or refused the certificate.
  ensure
    socket.close
  end

  def secure(socket)
    OpenSSL::SSL::SSLSocket.new(socket, @tls).tap(&:accept)
  end

  def read(stream, number)
    line = stream.gets or return
    http_method, target = line.split
    headers = {}
    until (line = stream.gets.to_s.chomp).empty?
      name, value = line.split(': ', 2)
      headers.merge!(name.downcase => value) { |_, first, second| "#{first}, #{second}" }
    end
    Request.new(http_method: http_method, target: target, headers: headers, connection: number,
                body: stream.read(headers['content-length'].to_i))
  end

  def next_answer(request)
    @lock.synchronize do
      @requests << request
      @plan.shift || @always || unplanned(request)
    end
  end

  def unplanned(request)
    @problems << "#{request.http_method} #{request.target} was not planned"
    ->(socket, _) { socket.write(self.class.http(501, 'not planned')) }
  end
end

# Gives an example its servers, and ends and checks them after it.
RSpec.shared_context 'with stub servers' do
  let(:stub_servers) { [] }

  def stub_server(**options) = StubServer.new(**options).tap { |server| stub_servers << server }

  # Waits until the block returns true. Fails if that takes long, but before a server closes an idle
  # connection by itself.
  def wait_until
    limit = Process.clock_gettime(Process::CLOCK_MONOTONIC) + StubServer::PATIENCE - 1
    until yield
      raise 'nothing changed' if Process.clock_gettime(Process::CLOCK_MONOTONIC) > limit

      sleep(0.01)
    end
  end

  after do |example|
    stub_servers.each(&:stop)
    stub_servers.each(&:verify) unless example.exception
  end
end
