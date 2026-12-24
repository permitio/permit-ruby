# frozen_string_literal: true

require 'ipaddr'
require 'net/http'
require 'openssl'
require 'timeout'
require 'uri'
require_relative 'deadline'
require_relative 'quiet'

module Permit
  module Internal
    # One HTTP request. `target` is the path with the query.
    Request = Data.define(:http_method, :target, :headers, :body) { include Quiet }

    # A reply with any status. The names of its headers are in small letters, and its body is bytes.
    Reply = Data.define(:status, :headers, :body) { include Quiet }

    # There is no complete reply.
    class NoReply < StandardError
      # Why there is none:
      # - `:lost`: no connection, or it broke
      # - `:timeout`: the time limit of the call was over
      # - `:too_large`: a success with a body above the limit
      # - `:closed`: the client was closed
      # - `:proxy_password`: the proxy refused its user and password
      # - `:proxy_setting`: the proxy in the environment is no `http` URL
      attr_reader :reason

      # Whether the server may have acted on the request.
      attr_reader :arrived

      # The text can quote the server or a proxy, so it has to be cleaned before anybody sees it.
      def initialize(reason, text = reason.to_s, arrived:)
        super(text)
        @reason = reason
        @arrived = arrived
      end
    end

    # The connections to one server. Threads share the object, and each running request has a
    # connection of its own.
    #
    # A connection serves another request only after a complete reply. In every other case it is
    # closed, also when `Timeout.timeout`, `Thread#raise` or `Thread#kill` of an application ends
    # the call. Else a call could read the reply to the call before it.
    class Connections
      include Quiet

      # Seconds that a connection stays open without a request.
      IDLE = 30
      # The largest body of a success, in bytes.
      MAX_BODY = 64 * 1024 * 1024
      # The part of the body of any other reply that is read.
      MAX_ERROR_BODY = 1024 * 1024

      METHODS = {
        'GET' => Net::HTTP::Get, 'POST' => Net::HTTP::Post, 'PUT' => Net::HTTP::Put,
        'PATCH' => Net::HTTP::Patch, 'DELETE' => Net::HTTP::Delete
      }.freeze
      # Some servers refuse these without a length.
      METHODS_WITH_BODY = %w[POST PUT PATCH].freeze

      # What Ruby raises if a connection cannot be opened, breaks, or gives no HTTP.
      LOST = [IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError, Net::ProtocolError,
              Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Timeout::Error].freeze

      # Whether a host is a name or an address of this machine itself.
      def self.loopback?(host)
        name = host.downcase.delete_suffix('.')
        name == 'localhost' || name.end_with?('.localhost') || IPAddr.new(name).loopback?
      rescue IPAddr::Error
        false
      end

      # `url` is a `URI` with `http` or `https`. `store` has the certificates of the authorities to
      # trust, in place of those of the system.
      def initialize(url, store: nil, env: ENV)
        @url = url
        @store = store
        @env = env
        @mutex = Mutex.new
        @idle = [] #: Array[[Net::HTTP, Float]]
        @pid = Process.pid
        @closed = false
      end

      # Sends the request once. Returns the {Reply} with any status, or raises {NoReply}.
      def exchange(request, deadline)
        http = checkout
        sent = whole = false
        left = deadline.left
        raise late(false) unless left.positive? # Timeout.timeout(0) would have no limit.

        reply, whole = Timeout.timeout(left) do
          http ||= connect
          limit(http, deadline)
          http.start unless http.started?
          sent = true
          receive(http, request, deadline)
        end
        reply
      rescue *LOST => e
        # With time left, a plain Timeout::Error comes from the application around this call.
        raise if e.instance_of?(Timeout::Error) && !deadline.passed?

        raise failure(e, sent, deadline), cause: nil
      ensure
        whole ? checkin(http) : discard(http)
      end

      # Closes the idle connections. A running request goes on, and its connection is closed after it.
      def close
        idle = @mutex.synchronize do
          @closed = true
          forget_after_fork
          @idle
        end
        idle.each { |http, _| discard(http) }
      end

      private

      # Uses `Net::HTTP` itself and at the time of a call, so that tools which replace it work.
      def connect
        http = Net::HTTP.new(@url.hostname, @url.port, *proxy)
        http.max_retries = 0 # Net::HTTP would send some requests again by itself.
        http.ignore_eof = false # A cut body would look complete.
        http.keep_alive_timeout = 2 * IDLE # Only `checkout` decides whether a connection is too old.
        if @url.scheme == 'https'
          http.use_ssl = true
          http.verify_mode = OpenSSL::SSL::VERIFY_PEER
          http.min_version = OpenSSL::SSL::TLS1_2_VERSION
          http.cert_store = @store if @store
        end
        http
      end

      # The host, port, user and password of the proxy, or nil for a direct connection. An `http`
      # URL has none, because the proxy would read the API key. With `https` it gets only a tunnel.
      def proxy
        return [nil] if @url.scheme == 'http' || Connections.loopback?(@url.hostname)

        found = @url.find_proxy(@env)
        return [nil] if found.nil?

        host = found.hostname.to_s
        raise URI::InvalidURIError if found.scheme != 'http' || host.empty?

        account = [found.user, found.password].map { |text| text && URI.decode_uri_component(text) }
        [host, found.port, *account]
      rescue URI::Error, ArgumentError
        # The message can quote the password of the proxy.
        raise NoReply.new(:proxy_setting, arrived: false), cause: nil
      end

      # Gives each step the time that is left. A step can be many reads, so this alone does not end
      # a server that sends one byte at a time: `Timeout.timeout` does.
      def limit(http, deadline)
        left = [deadline.left, 0.001].max
        http.open_timeout = left # The TLS handshake counts to it too.
        http.write_timeout = left
        http.read_timeout = left
      end

      # Returns the reply, and whether the connection is at the end of it.
      def receive(http, request, deadline)
        body = String.new
        response = http.request(message(request)) do |head|
          head.read_body do |piece|
            body << piece
            return [reply(head, body.byteslice(0, MAX_ERROR_BODY)), false] if cut?(head, body)

            limit(http, deadline)
          end
        end
        [reply(response, body), true]
      end

      def message(request)
        message = METHODS.fetch(request.http_method).new(request.target, request.headers)
        if request.body
          message.body = request.body
        elsif METHODS_WITH_BODY.include?(request.http_method)
          message['Content-Length'] = '0'
        end
        message
      end

      # Whether the rest of the body is left out.
      def cut?(head, body)
        return body.bytesize > MAX_ERROR_BODY unless head.is_a?(Net::HTTPSuccess)
        raise NoReply.new(:too_large, arrived: true) if body.bytesize > MAX_BODY

        false
      end

      def reply(head, body)
        Reply.new(status: head.code.to_i, headers: head.each_header.to_h, body: body)
      end

      def failure(error, sent, deadline)
        if error.is_a?(Timeout::Error)
          # Net::HTTP also raises one if the system gave up, with time left.
          return late(sent) if deadline.left < 0.1
        elsif deadline.passed?
          return late(sent)
        elsif error.is_a?(Net::HTTPClientException) && error.response.code == '407'
          return NoReply.new(:proxy_password, arrived: false)
        end

        NoReply.new(:lost, "#{error.class}: #{error.message}", arrived: sent)
      end

      def late(sent) = NoReply.new(:timeout, arrived: sent)

      # Returns an idle connection, or nil. The newest is used first, so that the others get old.
      # Testing or closing a connection can take long, so it happens outside the lock.
      def checkout
        loop do
          http, since = take
          return if http.nil?
          return http if Deadline.now - since < IDLE && quiet?(http)

          discard(http)
        end
      end

      def take
        @mutex.synchronize do
          raise NoReply.new(:closed, arrived: false) if @closed

          forget_after_fork
          @idle.pop
        end
      end

      # Keeps a connection for the next request, and closes those that nobody used for some time.
      def checkin(http)
        gone = @mutex.synchronize do
          now = Deadline.now
          next [[http, now]] if @closed

          gone, @idle = @idle.partition { |_, since| now - since >= IDLE }
          @idle.push([http, now])
          gone
        end
        gone.each { |old, _| discard(old) }
      end

      # The parent process still uses its connections. Closing one here would end it there too.
      def forget_after_fork
        return if @pid == Process.pid

        @idle = []
        @pid = Process.pid
      end

      def discard(http)
        http.finish if http&.started?
      rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
        nil # It was broken already.
      end

      # Whether nothing is left to read. A connection that the server closed has an end to read, and
      # bytes behind a reply would be taken for the next one. If a version of Net::HTTP has other
      # parts inside, the answer is no, and each request opens a connection.
      def quiet?(http)
        socket = http.instance_variable_get(:@socket)
        return false if socket.nil? || socket.closed?
        return false unless socket.instance_variable_get(:@rbuf_empty) == true

        socket.io.read_nonblock(1, exception: false) == :wait_readable
      rescue IOError, SystemCallError, OpenSSL::SSL::SSLError
        false
      end
    end
  end
end
