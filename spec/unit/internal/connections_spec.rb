# frozen_string_literal: true

require 'pp'
require_relative '../../support/subprocess'
require_relative '../../support/transport'

RSpec.describe 'Permit::Internal::Connections' do
  include Subprocess

  include_context 'with connections'

  # Returns a list that gets each Net::HTTP which is made from now on.
  def watch_net_http
    made = []
    allow(Net::HTTP).to(receive(:new).and_wrap_original do |new, *args|
      new.call(*args).tap { |http| made << http }
    end)
    made
  end

  describe 'a request' do
    it 'goes out as it is, and its reply comes back' do
      server.reply(201, '{"key":"jane"}', headers: { 'X-Request-ID' => 'r-1' })

      reply = send_one('POST', '/users?page=2', body: '{"é":1}',
                                                headers: { 'Content-Type' => 'application/json' })

      expect(reply).to have_attributes(status: 201, body: '{"key":"jane"}')
      expect(reply.headers).to include('x-request-id' => 'r-1')
      expect(server.requests.first).to have_attributes(
        http_method: 'POST', target: '/users?page=2', body: '{"é":1}'.b,
        headers: include('authorization' => 'Bearer a-hidden-key', 'content-length' => '8',
                         'content-type' => 'application/json')
      )
    end

    it 'has a length of 0 if a method with a body has none' do
      server.always { [200] }
      %w[GET DELETE POST PUT PATCH].each { |http_method| send_one(http_method) }

      expect(server.requests.map { |request| request.headers['content-length'] })
        .to eq([nil, nil, '0', '0', '0'])
      names = server.requests.flat_map { |request| request.headers.keys }
      expect(names).not_to include('content-type')
    end

    it 'can have a body for a DELETE' do
      server.reply(204)
      send_one('DELETE', '/', body: '{}', headers: { 'Content-Type' => 'application/json' })

      expect(server.requests.first).to have_attributes(
        http_method: 'DELETE', body: '{}', headers: include('content-length' => '2')
      )
    end

    it 'prints nothing of itself or its reply' do
      server.reply(200, 'a-hidden-body')
      sent = request
      texts = [sent, send_one, connections].flat_map do |object|
        [object.inspect, object.to_s, PP.pp([object], +'')]
      end

      expect(texts.join).not_to include('hidden')
      expect(sent.inspect).to eq('#<Permit::Internal::Request>')
    end
  end

  describe 'a reply' do
    it 'can have any status, and a redirect is not followed' do
      other = stub_server
      [301, 307, 404, 407, 503].each do |status|
        server.reply(status, 'text', headers: { 'Location' => other.url })

        expect(send_one).to have_attributes(status: status, body: 'text')
      end
      expect(other.requests).to be_empty
    end

    it 'comes after a reply that is only information' do
      server.answer do |socket|
        socket.write("HTTP/1.1 103 Early Hints\r\n\r\n#{StubServer.http(200, 'ok')}")
      end

      expect(send_one).to have_attributes(status: 200, body: 'ok')
    end

    it 'can come in chunks' do
      server.answer do |socket|
        socket.write("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n2\r\nab\r\n1\r\nc\r\n" \
                     "0\r\n\r\n")
      end

      expect(send_one.body).to eq('abc')
    end

    ['0-1/9', '5-3/9', "#{'9' * 30}-3/9", 'some'].each do |range|
      it "is read to its end, also if it says that it is the part #{range}" do
        server.stall(0, "HTTP/1.1 200 OK\r\nContent-Range: bytes #{range}\r\n\r\nabcd")

        expect(send_one.body).to eq('abcd')
      end
    end

    it 'is not unpacked' do
      packed = Zlib.gzip('{}')
      server.reply(200, packed, headers: { 'Content-Encoding' => 'gzip' })

      expect(send_one.body).to eq(packed)
    end

    it 'can have a body of 64 MiB' do
      server.reply(200, 'x' * (64 * 1024 * 1024))

      expect(send_one(seconds: 30).body.bytesize).to eq(64 * 1024 * 1024)
    end

    it 'cannot be larger if it is a success' do
      server.reply(201, 'x' * ((64 * 1024 * 1024) + 1), headers: { 'X-Request-ID' => 'r-1' })

      expect { send_one(seconds: 30) }.to raise_error(internal('NoReply')) { |error|
        expect(error).to have_attributes(reason: :too_large, arrived: true, cause: nil)
        expect(error.reply).to have_attributes(status: 201, body: '',
                                               headers: include('x-request-id' => 'r-1'))
      }
    end

    it 'can have a head of almost 1 MiB' do
      # A header alone can have 64 KiB with the Net::HTTP of Ruby 4.1.
      server.reply(200, 'ok', headers: (1..20).to_h { |nth| ["X-Long-#{nth}", 'x' * 50_000] })

      expect(send_one.body).to eq('ok')
    end

    long = 'x' * 2 * 1024 * 1024
    {
      'a header' => "HTTP/1.1 200 OK\r\nX-Long: #{long}\r\nContent-Length: 0\r\n\r\n",
      'many headers' => "HTTP/1.1 200 OK\r\n#{"X: x\r\n" * 300_000}Content-Length: 0\r\n\r\n",
      'a line between two chunks' => "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" \
                                     "2\r\nab\r\n1;#{long}\r\nc\r\n0\r\n\r\n",
      'a line behind the body' => "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n" \
                                  "2\r\nab\r\n0\r\nX-Long: #{long}\r\n\r\n"
    }.each do |what, bytes|
      it "cannot have more than 1 MiB outside of the body, such as #{what}" do
        server.stall(0, bytes)

        expect { send_one }.to raise_no_reply(:lost, /longer than 1 MiB/, arrived: true)
      end
    end

    it 'can have a body of 1 MiB if it is an error' do
      server.reply(500, 'x' * 1024 * 1024)
      server.reply(200, 'next')

      expect([send_one.body.bytesize, send_one.body]).to eq([1024 * 1024, 'next'])
      expect(server.requests.map(&:connection)).to eq([1, 1])
    end

    it 'is cut after 1 MiB if it is an error, and its connection is closed' do
      server.reply(500, "#{'x' * 1024 * 1024}y")
      server.reply(200, 'next')

      expect(send_one.body).to eq('x' * 1024 * 1024)
      wait_until { server.connected.zero? }
      expect(send_one.body).to eq('next')
    end
  end

  describe 'a lost connection' do
    %w[GET PUT DELETE POST].each do |http_method|
      it "does not make it send a #{http_method} twice" do
        server.drop
        server.cut

        2.times { expect { send_one(http_method) }.to raise_no_reply(:lost, arrived: true) }
        expect(server.requests.size).to eq(2)
      end
    end

    it 'says that nothing arrived if there was no connection' do
      free = TCPServer.new('127.0.0.1', 0)
      port = free.addr[1]
      free.close

      expect { send_one(on: connect("http://127.0.0.1:#{port}")) }
        .to raise_no_reply(:lost, /\AErrno::ECONNREFUSED: /, arrived: false)
    end

    it 'is also one that the system gives up while there is time left' do
      allow(TCPSocket).to receive(:open).and_raise(Errno::ETIMEDOUT)

      expect { send_one }.to raise_no_reply(:lost, /timed out/, arrived: false)
    end

    ["no HTTP\r\n\r\n", "HTTP/1.1 200 OK\r\nContent-Length: some\r\n\r\n",
     "HTTP/1.1 200 OK\r\n", "HTTP/1.1 200 OK\r\nContent-Length: 0\r\n",
     "HTTP/1.1 204 No Content\r\nX-Note: a",
     "HTTP/1.1 200 OK\r\nno header\r\n\r\n", "HTTP 200 OK\r\nContent-Length: 0\r\n\r\n",
     "HTTP/1.1 503 No\r\nX-Note: a\rb\r\nContent-Length: 0\r\n\r\n",
     "HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\nsome\r\n"].each do |bytes|
      it "is also a reply such as #{bytes.inspect}" do
        server.stall(0, bytes)

        expect { send_one }.to raise_no_reply(:lost, arrived: true)
      end
    end
  end

  it 'raises for a request that is not valid, and sends nothing' do
    expect { send_one(headers: { 'X-Note' => "a\nb" }) }.to raise_error(ArgumentError)
    expect(server.requests).to be_empty
  end

  describe 'the time limit' do
    let(:head) { "HTTP/1.1 200 OK\r\nContent-Length: 200\r\n\r\n" }

    # Sends a request that the server does not answer within a second. Returns the seconds that it
    # took. A slow machine needs a part of the limit to open the connection.
    def send_in_vain
      seconds { expect { send_one(seconds: 1) }.to raise_no_reply(:timeout, arrived: true) }
    end

    it 'ends a call without a reply' do
      server.stall(5)

      expect(send_in_vain).to be_between(1, 3)
    end

    it 'ends a head that comes one byte at a time' do
      server.drip(head, every: 0.1) # Each byte is in time, and all of them take 4 seconds.

      expect(send_in_vain).to be_between(1, 3)
    end

    it 'ends a body that stops' do
      server.stall(5, "#{head}{\"allow\"")

      expect(send_in_vain).to be_between(1, 3)
    end

    it 'ends a body that stops in the middle of a chunk' do
      server.stall_in_chunk

      expect(send_in_vain).to be_between(1, 1.9)
    end

    it 'ends a body that comes one byte at a time' do
      server.answer do |socket|
        socket.write(head)
        200.times do
          socket.write('x')
          sleep(0.02)
        end
      end

      expect(send_in_vain).to be_between(1, 3)
    end

    it 'can be longer than the limits that Net::HTTP has by itself' do
      made = watch_net_http
      server.reply(200)
      send_one(seconds: 300)

      expect(made.flat_map { |http| [http.open_timeout, http.read_timeout, http.write_timeout] })
        .to match([be_within(1).of(300)] * 3)
    end

    it 'sends nothing if it is over' do
      server.reply(200)
      send_one

      [0, -1].each do |seconds|
        expect { send_one(seconds: seconds) }.to raise_no_reply(:timeout, arrived: false)
      end
      expect(server.requests.size).to eq(1)
    end

    it 'is that of the call, also on a connection from a call with less time' do
      server.reply(200)
      server.reply(200, 'late', delay: 0.5)
      send_one(seconds: 0.3)

      expect(send_one.body).to eq('late')
      expect(server.requests.map(&:connection)).to eq([1, 1])
    end
  end

  describe 'a connection' do
    # Moves the clock of the SDK by so many seconds from the real time.
    def move_clock(seconds)
      allow(internal('Deadline')).to(receive(:now).and_wrap_original { |now| now.call + seconds })
    end

    it 'serves one request after the other' do
      server.always { |request| [200, request.target] }

      expect(Array.new(3) { |number| send_one('GET', "/#{number}").body }).to eq(%w[/0 /1 /2])
      expect(server.requests.map(&:connection)).to eq([1, 1, 1])
    end

    it 'is replaced if the server closed it, and the request is sent once' do
      server.answer do |socket|
        socket.write(StubServer.http(200, 'first'))
        :close
      end
      json = { 'Content-Type' => 'application/json' }
      server.reply(200, 'second')
      send_one
      wait_until { server.connected.zero? }

      expect(send_one('POST', '/', body: '{}', headers: json).body).to eq('second')
      expect(server.requests.map(&:connection)).to eq([1, 2])
    end

    it 'is replaced if the server said that it closes it' do
      server.reply(200, headers: { 'Connection' => 'close' })
      server.reply(200)
      2.times { send_one }

      expect(server.requests.map(&:connection)).to eq([1, 2])
    end

    it 'is replaced if there are bytes behind the reply' do
      server.extra(StubServer.http(200, 'wrong'), 'first')
      server.reply(200, 'second')

      expect(Array.new(2) { send_one.body }).to eq(%w[first second])
      expect(server.requests.map(&:connection)).to eq([1, 2])
    end

    it 'is replaced if bytes come after the reply was read' do
      sockets = []
      allow(TCPSocket).to(receive(:open).and_wrap_original do |open, *args, **options|
        open.call(*args, **options).tap { |socket| sockets << socket }
      end)
      read = Queue.new
      server.answer do |socket|
        socket.write(StubServer.http(200, 'first'))
        read.pop
        socket.write(StubServer.http(200, 'wrong'))
      end
      server.reply(200, 'second')

      expect(send_one.body).to eq('first')
      read << true
      expect(sockets.first.wait_readable(4)).to be_truthy # They need a moment to arrive.
      expect(send_one.body).to eq('second')
    end

    # Sends two requests. The server closes the connection just before the second one, so that
    # Net::HTTP opens another one by itself, and answers there with these bytes.
    def send_and_reopen(bytes)
      made = watch_net_http
      ending = Queue.new
      server.answer { |socket| socket.write(StubServer.http(200)) && ending.pop }
      server.stall(0, bytes)
      send_one
      allow(made.first).to(receive(:request).and_wrap_original do |request, *args, &block|
        ending << :close
        wait_until { server.connected.zero? }
        request.call(*args, &block)
      end)
      send_one
    end

    { StubServer.http(200, headers: { 'X-Long' => 'x' * 2_000_000 }) => /is longer than 1 MiB/,
      "HTTP/1.1 200 OK\r\n" => /has no end/ }.each do |bytes, problem|
      it "is checked too if Net::HTTP opens it by itself, for a head that #{problem.source}" do
        expect { send_and_reopen(bytes) }.to raise_no_reply(:lost, problem, arrived: true)
        expect(server.requests.map(&:connection)).to eq([1, 2])
      end
    end

    it 'is replaced after 30 seconds without a request' do
      server.always { [200] }
      send_one
      [29, 58, 89].each do |later|
        move_clock(later)
        send_one
      end

      expect(server.requests.map(&:connection)).to eq([1, 1, 1, 2])
      wait_until { server.connected == 1 }
    end

    it 'is closed after 30 seconds also if a newer one serves the requests' do
      3.times { server.reply(200, delay: 0.1) }
      server.always { [200] }
      Array.new(3) { Thread.new { send_one } }.each(&:join)
      expect(server.connected).to eq(3)
      [20, 40].each do |later|
        move_clock(later)
        send_one
      end

      wait_until { server.connected == 1 }
    end
  end

  describe 'an application that ends a call' do
    # The first reply comes when the client closes that connection, or sends the next request on it.
    # If the call goes on instead, the example fails.
    before do
      server.answer do |socket|
        wait_until { socket.wait_readable(0) }
        socket.write(StubServer.http(200, 'first'))
      end
      server.reply(200, 'second')
    end

    # The replies to the next call, and to the call before it, came on two connections.
    def next_reply
      body = send_one.body
      [body, server.requests.map(&:connection)]
    end

    it 'gets its own Timeout::Error' do
      expect { Timeout.timeout(1) { send_one } }
        .to raise_error(Timeout::Error, 'execution expired')
      expect(next_reply).to eq(['second', [1, 2]])
    end

    it 'gets its own class, also if that is Timeout::Error' do
      expect { Timeout.timeout(1, Timeout::Error, 'mine') { send_one } }
        .to raise_error(Timeout::Error, 'mine')
      expect(next_reply).to eq(['second', [1, 2]])
    end

    it 'gets its own class, also if that is a kind of Timeout::Error' do
      own = Class.new(Timeout::Error)

      expect { Timeout.timeout(1, own) { send_one } }.to raise_error(own, 'execution expired')
      expect(next_reply).to eq(['second', [1, 2]])
    end

    it 'can raise in the thread' do
      thread = Thread.new { send_one }
      thread.report_on_exception = false
      wait_until { server.requests.any? }
      thread.raise(KeyError, 'mine')

      expect { thread.value }.to raise_error(KeyError, 'mine')
      expect(next_reply).to eq(['second', [1, 2]])
    end

    it 'can kill the thread' do
      thread = Thread.new { send_one }
      wait_until { server.requests.any? }
      thread.kill.join

      expect(next_reply).to eq(['second', [1, 2]])
    end
  end

  describe 'an application that ends a call in the middle of a chunk' do
    before { server.stall_in_chunk }

    it 'gets its own Timeout::Error at once' do
      took = seconds do
        expect { Timeout.timeout(1) { send_one(seconds: 4) } }
          .to raise_error(Timeout::Error, 'execution expired')
      end

      expect(took).to be < 3
    end

    it 'can kill the thread at once' do
      thread = Thread.new { send_one(seconds: 3) }
      thread.report_on_exception = false
      wait_until { server.requests.any? }
      sleep(0.2) # The start of the reply needs a moment to arrive.

      expect(seconds { thread.kill.join }).to be < 2
    end
  end

  describe 'a Timeout of an application that ends together with the time limit' do
    def class_of_error
      yield
      nil
    rescue StandardError, Timeout::ExitException => e
      e.class
    end

    # The error of a request in each thread, and the one that comes after it.
    def errors(on)
      threads = Array.new(60) do |number|
        Thread.new do
          sleep(0.02) # Until all threads are there.
          limit = [0.0995, 0.1, 0.1005][number % 3]
          [class_of_error { Timeout.timeout(limit) { send_one(on: on, seconds: 0.1) } },
           class_of_error { sleep(0.05) }]
        end
      end
      threads.map(&:value).uniq
    end

    let(:one_error) { [[Timeout::Error, nil], [internal('NoReply'), nil]] }

    it 'gives one error, which an application can rescue' do
      server.always { sleep(1) && [200] }

      expect(errors(connections) - one_error).to eq([])
    end

    it 'gives one error while the connection is opened too' do
      silent = TCPServer.new('127.0.0.1', 0) # Nobody accepts, so the handshake waits.

      expect(errors(connect("https://localhost:#{silent.addr[1]}")) - one_error).to eq([])
    ensure
      silent.close
    end
  end

  describe 'an application that defers errors' do
    let(:result) { [] }

    # Each line of the reply is in time, and the last one comes when an error waits for the thread
    # of the example.
    before do
      thread = Thread.current
      server.answer do |socket|
        socket.write("HTTP/1.1 200 OK\r\n")
        wait_until do
          socket.write("X-Line: more\r\n")
          thread.pending_interrupt?
        end
        socket.write("Content-Length: 0\r\n\r\n")
      end
    end

    # Sends a request that nothing can interrupt. Keeps the status of the reply, and whether an
    # error waits for the thread afterwards.
    def send_deferred(**)
      Thread.handle_interrupt(Exception => :never) do
        result.push(send_one(**).status, Thread.pending_interrupt?)
      end
    end

    it 'gets the reply first, and its own Timeout::Error after the deferred part' do
      expect { Timeout.timeout(0.1) { send_deferred } }
        .to raise_error(Timeout::Error, 'execution expired')
      expect(result).to eq([200, true])
    end

    it 'gets no error of the SDK after that part' do
      send_deferred(seconds: 1) # A slow machine needs a part of it to open the connection.

      expect(result).to eq([200, false])
    end
  end

  describe '#close' do
    it 'ends idle connections, and refuses the next request' do
      server.reply(200)
      send_one
      connections.close

      wait_until { server.connected.zero? }
      expect { send_one }.to raise_no_reply(:closed, arrived: false)
      expect { connections.close }.not_to raise_error
    end

    it 'lets a running request get its reply, and closes its connection then' do
      server.reply(200, 'late', delay: 0.2)
      thread = Thread.new { send_one }
      wait_until { server.requests.any? }
      connections.close

      expect(server.connected).to eq(1)
      expect(thread.value.body).to eq('late')
      wait_until { server.connected.zero? }
    end
  end

  it 'gives each of 32 threads its own replies' do
    server.always { |request| [200, request.target] }
    wrong = Array.new(32) do |thread|
      Thread.new do
        Array.new(20) { |number| "/#{thread}-#{number}" }
             .reject { |target| send_one('GET', target).body == target }
      end
    end

    expect(wrong.flat_map(&:value)).to eq([])
    expect(server.requests.map(&:connection).uniq.size).to be <= 32
  end

  it 'opens a connection of its own in a forked process, and leaves that of the parent alone' do
    server.always { |request| [200, request.target] }
    send_one
    pid = fork do
      own = send_one('GET', '/child').body == '/child'
      connections.close
      exit!(own ? 0 : 1)
    end

    expect(Process.wait2(pid).last).to be_success
    expect(send_one('GET', '/parent').body).to eq('/parent')
    expect(server.requests.map(&:connection)).to eq([1, 2, 1])
  end

  it 'works with WebMock, which replaces Net::HTTP in the tests of an application' do
    output = run_ruby(<<~RUBY)
      $VERBOSE = false # The warnings of WebMock are not ours.
      require 'permit-sdk'
      require 'permit/internal/connections'
      require 'webmock'
      include WebMock::API
      WebMock.enable!
      stub_request(:post, 'http://pdp.test/allowed').with(body: '{}').to_return(body: 'stubbed')
      request = Permit.const_get('Internal::Request')
                      .new(http_method: 'POST', target: '/allowed', headers: {}, body: '{}')
      connections = Permit.const_get('Internal::Connections').new(URI('http://pdp.test'), env: {})
      2.times do
        reply = connections.exchange(request, Permit.const_get('Internal::Deadline').new(2))
        puts reply.status, reply.body
      end
    RUBY

    expect(output).to eq("200\nstubbed\n200\nstubbed\n")
  end

  describe '.loopback?' do
    %w[localhost LOCALHOST localhost. pdp.localhost 127.0.0.1 127.8.9.1 ::1
       ::ffff:127.0.0.1].each do |host|
      it("knows #{host}") { expect(internal('Connections').loopback?(host)).to be(true) }
    end

    %w[api.permit.io localhost.test notlocalhost 128.0.0.1 0.0.0.0 ::2 127.test 1].each do |host|
      it("does not take #{host}") { expect(internal('Connections').loopback?(host)).to be(false) }
    end
  end
end
