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

    Idle = Data.define(:connection, :since) { include Quiet }

    # A connection without a request, and the time since when it has none. The connection knows the
    # password of its proxy, so a closure keeps it away from tools that read variables.
    class Idle
      def http = connection.call
    end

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

      # The {Reply} without its body if that is too large, else nil.
      attr_reader :reply

      # The text can quote the server or a proxy, so it has to be cleaned before anybody sees it.
      def initialize(reason, text = reason.to_s, arrived:, reply: nil)
        super(text)
        @reason = reason
        @arrived = arrived
        @reply = reply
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

      # A socket that knows whether its last wait for bytes ended without any: the time was up, an
      # exception came, or the thread was killed.
      module Waiting
        def wait_readable(timeout = nil)
          @in_vain = timeout != 0 # That is a question and no wait.
          ready = super
          @in_vain = false if ready
          ready
        end

        def in_vain? = @in_vain
      end

      # A socket that gives only so many bytes, and knows whether the server ended the connection.
      # Net::HTTP reads a line up to its end, however long it is, and any number of headers. If the
      # connection ends inside the headers, it takes that for their end.
      module Rationed
        attr_writer :ration
        attr_reader :ended

        def read_nonblock(*, **)
          # What ends a call in the middle of a chunk goes through an `ensure` of Net::HTTP that
          # reads the line break behind the chunk. It gets one here, because it would wait for that
          # too, and then raise its own error in place of the first.
          return +"\r\n" if to_io.in_vain? # steep:ignore NoMethod

          read = super
          @ended = read.nil?
          return read unless read.is_a?(String)

          @ration -= read.bytesize
          raise IOError, 'the head of the reply is longer than 1 MiB' if @ration.negative?

          read
        end
      end

      # Net::HTTP calls `on_connect` for each connection that it opens. If the server closed the old
      # one just before a request, it opens another one by itself.
      module Limited
        private

        def on_connect
          super # steep:ignore UnexpectedSuper
          Connections.socket(self)&.ration = MAX_HEAD
        end

        # Does the TLS handshake. Net::HTTP itself closes the socket only after a StandardError, and
        # an application can end the call with something else.
        def ssl_socket_connect(socket, _timeout)
          done = false
          begin
            super # steep:ignore UnexpectedSuper
            done = true
          ensure
            socket.close unless done
          end
        end
      end

      # The time limit is over. This class is the SDK's own, so that nothing here is about a Timeout
      # of the application. Net::HTTP closes a socket that it is still opening after a StandardError
      # like this one, also while a proxy opens its tunnel.
      class Late < Net::OpenTimeout
      end

      # Seconds after which an idle connection is not used again.
      MAX_IDLE = 30
      # The largest body of a success, in bytes.
      MAX_BODY = 64 * 1024 * 1024
      # The most bytes that are read before a piece of the body comes.
      MAX_HEAD = 1024 * 1024
      # The same after a piece. Net::HTTP reads 16 KiB at once, so its buffer can have that much
      # more already. From Ruby 4.1 on, it raises an error of its own for a line of over 1 MiB.
      MAX_BETWEEN = MAX_HEAD - (16 * 1024)
      # The part of the body of any other reply that is read.
      MAX_ERROR_BODY = 1024 * 1024

      METHODS = {
        'GET' => Net::HTTP::Get, 'POST' => Net::HTTP::Post, 'PUT' => Net::HTTP::Put,
        'PATCH' => Net::HTTP::Patch, 'DELETE' => Net::HTTP::Delete
      }.freeze
      # Some servers refuse these without a length.
      METHODS_WITH_BODY = %w[POST PUT PATCH].freeze

      # What Ruby raises if a connection cannot be opened, breaks, or gives no HTTP. An
      # ArgumentError is about a line break inside a header of the reply.
      LOST = [IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError, Net::ProtocolError,
              Net::HTTPBadResponse, Net::HTTPHeaderSyntaxError, Net::OpenTimeout, Net::ReadTimeout,
              Net::WriteTimeout, ArgumentError].freeze

      # Whether a host is a name or an address of this machine itself.
      def self.loopback?(host)
        name = host.downcase.delete_suffix('.')
        # On Ruby 3.3, only `native` knows the form ::ffff:127.0.0.1.
        name == 'localhost' || name.end_with?('.localhost') || IPAddr.new(name).native.loopback?
      rescue IPAddr::Error
        false
      end

      # Returns the {Rationed} socket that an open connection has now, else nil.
      def self.socket(http)
        # Tools that replace Net::HTTP have no socket there.
        socket = http.instance_variable_get(:@socket)&.instance_variable_get(:@io) or return
        socket.to_io.extend(Waiting) # With TLS, the waits happen on the socket below.
        socket.extend(Rationed)
      end

      # `url` is a `URI` with `http` or `https`. `store` has the certificates of the authorities to
      # trust, in place of those of the system.
      def initialize(url, store: nil, env: ENV)
        @url = url
        @host = url.hostname.to_s
        @store = store
        @env = -> { env } # A closure, because the environment has secrets.
        @mutex = Mutex.new
        @idle = [] #: Array[Idle]
        @pid = Process.pid
        @closed = false
      end

      # Sends the request once. Returns the {Reply} with any status, or raises {NoReply}.
      def exchange(request, deadline)
        message = message(request) # First, because its ArgumentError is not about a reply.
        http = checkout
        sent = whole = false
        begin
          used = within(deadline) { started(http ||= connect, deadline) }
          sent = true
          reply, whole = within(deadline) { receive(used, message, deadline) }
          reply
        rescue *LOST => e
          raise failure(e, sent, deadline), cause: nil
        ensure
          http && whole ? checkin(http) : discard(http)
        end
      end

      # Closes the idle connections. A running request goes on, and then its connection is closed.
      def close
        idle = @mutex.synchronize do
          @closed = true
          forget_after_fork
          @idle
        end
        idle.each { |old| discard(old.http) }
      end

      private

      # Runs the block until the deadline at most. Else {Late} ends it.
      #
      # If a Timeout of the application ends the block at the same moment, Ruby raises {Late} some
      # time later, where nobody rescues it. So it is taken out here.
      def within(deadline, &)
        left = deadline.left
        raise late(false) unless left.positive? # Timeout.timeout(0) would have no limit.

        Timeout.timeout(left, Late, &)
      ensure
        take_out if Thread.pending_interrupt?
      end

      # Any other exception stays where it is, because the application can defer its own.
      def take_out
        Thread.handle_interrupt(Late => :immediate) { Thread.pass }
      rescue Late
        nil
      end

      # Uses `Net::HTTP` itself and at the time of a call, so that tools which replace it work.
      def connect
        host, port, user, password = proxy
        http = Net::HTTP.new(@host, @url.port, host, port, user, password).extend(Limited)
        http.max_retries = 0 # Net::HTTP would send some requests again by itself.
        # Else a cut body would look complete.
        http.ignore_eof = false # steep:ignore NoMethod
        http.keep_alive_timeout = 2 * MAX_IDLE # Only `checkout` decides what is too old.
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
        return if @url.scheme == 'http' || Connections.loopback?(@host)

        found = @url.find_proxy(@env.call)
        return if found.nil?

        host = found.hostname.to_s
        raise URI::InvalidURIError if found.scheme != 'http' || host.empty?

        user, password = [found.user, found.password].map do |text|
          text && URI.decode_uri_component(text)
        end
        [host, found.port, user, password]
      rescue URI::Error, ArgumentError
        # The message can quote the password of the proxy.
        raise NoReply.new(:proxy_setting, arrived: false), cause: nil
      end

      # Returns the connection, which is open then.
      def started(http, deadline)
        limit(http, deadline)
        http.started? ? http : http.start
      end

      # Gives each step the time that is left. A step can be many reads, so this alone does not end
      # a server that sends one byte at a time: `Timeout.timeout` does. An open connection also gets
      # a new ration.
      def limit(http, deadline, ration = MAX_HEAD)
        left = [deadline.left, 0.001].max
        http.open_timeout = left # The TLS handshake counts to it too.
        http.write_timeout = left
        http.read_timeout = left
        Connections.socket(http)&.ration = ration
      end

      # Returns the reply, and whether the connection is at the end of it.
      def receive(http, message, deadline)
        limit(http, deadline)
        body = ''.b
        response = http.request(message) do |head|
          raise EOFError, 'the head of the reply has no end' if Connections.socket(http)&.ended

          # Net::HTTP needs a version to decide about the connection, and takes the size of a part,
          # which nobody asked for, for that of the body.
          raise Net::HTTPBadResponse, 'no HTTP version' if head.http_version.nil?

          head.delete('Content-Range')
          head.read_body do |piece|
            body << piece
            next limit(http, deadline, MAX_BETWEEN) unless cut?(head, body)

            body.slice!(MAX_ERROR_BODY..)
            return [reply(head, body), false]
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
          # Else some versions of Net::HTTP would send an empty form, with its Content-Type.
          message.define_singleton_method(:request_body_permitted?) { false }
        end
        message
      end

      # Whether the rest of the body is left out.
      def cut?(head, body)
        return body.bytesize > MAX_ERROR_BODY unless head.is_a?(Net::HTTPSuccess)
        return false if body.bytesize <= MAX_BODY

        raise NoReply.new(:too_large, arrived: true, reply: reply(head, ''))
      end

      def reply(head, body)
        Reply.new(status: head.code.to_i, headers: head.each_header.to_h, body: body)
      end

      def failure(error, sent, deadline)
        # If the system gives up, Net::HTTP raises a Timeout::Error too, with time left.
        if deadline.passed? || (error.is_a?(Timeout::Error) && deadline.left < 0.1)
          late(sent)
        elsif error.is_a?(Net::HTTPClientException) && error.response.code == '407' # steep:ignore
          NoReply.new(:proxy_password, arrived: false)
        else
          NoReply.new(:lost, "#{error.class}: #{error.message}", arrived: sent)
        end
      end

      def late(sent) = NoReply.new(:timeout, arrived: sent)

      # Returns an idle connection, or nil. The newest is used first, so that the others get old.
      # Testing or closing a connection can take long, so it happens outside the lock.
      def checkout
        loop do
          idle = take or return
          return idle.http if Deadline.now - idle.since < MAX_IDLE && quiet?(idle.http)

          discard(idle.http)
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
          idle = Idle.new(connection: -> { http }, since: now)
          next [idle] if @closed

          gone, @idle = @idle.partition { |old| now - old.since >= MAX_IDLE }
          @idle.push(idle)
          gone
        end
        gone.each { |old| discard(old.http) }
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
