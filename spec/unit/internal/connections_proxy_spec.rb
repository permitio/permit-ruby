# frozen_string_literal: true

require 'tempfile'
require_relative '../../support/stored_texts'
require_relative '../../support/subprocess'
require_relative '../../support/test_authority'
require_relative '../../support/transport'

# 0.0.0.0 reaches this machine, but is no loopback address. So these examples need no other host.
RSpec.describe 'Permit::Internal::Connections' do
  include StoredTexts
  include Subprocess

  include_context 'with connections'

  let(:authority) { TestAuthority.new }
  let(:proxy) { stub_server }

  def with_proxy(url, setting = 'https_proxy', address: proxy.url, **more)
    connect(url, env: { setting => address, **more.transform_keys(&:to_s) }, store: authority.store)
  end

  context 'with an http URL and a proxy in the environment' do
    %w[http_proxy HTTP_PROXY https_proxy HTTPS_PROXY all_proxy ALL_PROXY].each do |setting|
      it "connects directly, whatever #{setting} says" do
        server.reply(200, 'direct')

        expect(send_one(on: with_proxy(server.url('0.0.0.0'), setting)).body).to eq('direct')
        expect(proxy.requests).to be_empty
      end
    end
  end

  context 'with an https URL and a proxy in the environment' do
    let(:server) { stub_server(tls: authority.server_context('IP:0.0.0.0')) }
    let(:url) { server.url('0.0.0.0') }

    # Lets the proxy connect to the server, as a real one does.
    def tunnel
      proxy.answer do |socket|
        target = TCPSocket.new('127.0.0.1', server.port)
        socket.write("HTTP/1.1 200 Connected\r\n\r\n")
        copy = Thread.new { IO.copy_stream(socket, target) }
        copy.report_on_exception = false # It ends with the connection.
        IO.copy_stream(target, socket)
        :close
      end
    end

    %w[https_proxy HTTPS_PROXY].each do |setting|
      it "uses the one of #{setting}, which does not see the API key" do
        tunnel
        server.reply(200, 'tunnelled')

        expect(send_one(on: with_proxy(url, setting)).body).to eq('tunnelled')
        expect(proxy.requests).to contain_exactly(
          have_attributes(http_method: 'CONNECT', target: "0.0.0.0:#{server.port}")
        )
        expect(proxy.requests.first.headers.keys).to eq(%w[host])
      end
    end

    context 'with a client in a process of its own' do
      let(:server) { stub_server(tls: authority.server_context('DNS:localhost,IP:0.0.0.0')) }

      # Asks the API through the proxy, and the PDP directly. OpenSSL looks only once for the
      # certificates of the system, which are those of `authority` here.
      def ask_both(ca_file)
        Tempfile.create('system') do |system|
          system.write(authority.certificate.to_pem)
          system.flush
          run_ruby(<<~RUBY, env: { 'SSL_CERT_FILE' => system.path, 'https_proxy' => proxy.url })
            require 'permit-sdk'
            permit = Permit::Client.new(api_key: 'a-key', api_url: '#{url}', max_retries: 0,
                                        pdp_url: '#{server.url('localhost')}',
                                        ca_file: #{ca_file.inspect})
            [-> { permit.projects.list.items }, -> { permit.check('jane', 'read', 'document') }]
              .each do |call|
                p call.call
              rescue Permit::ConnectionError => e
                puts e.message[/certificate verify failed/] || e.message
              end
          RUBY
        end
      end

      it 'trusts the authorities of the system only if there is no ca_file' do
        2.times { tunnel }
        server.always { |request| [200, request.target == '/allowed' ? '{"allow":true}' : '[]'] }

        expect(ask_both(nil)).to eq("[]\ntrue\n")
        Tempfile.create('other') do |other|
          other.write(TestAuthority.new('Other').certificate.to_pem)
          other.flush
          expect(ask_both(other.path)).to eq("certificate verify failed\n" * 2)
        end
        expect(server.requests.size).to eq(2)
      end
    end

    it 'gives the proxy the decoded user and password' do
      proxy.reply(502)
      address = "http://us%C3%A9r:p%40ss%3A@127.0.0.1:#{proxy.port}"

      expect { send_one(on: with_proxy(url, address: address)) }
        .to raise_no_reply(:lost, arrived: false)
      expect(proxy.requests.first.headers['proxy-authorization'])
        .to eq("Basic #{['usér:p@ss:'].pack('m0')}")
    end

    it 'has the password in no variable, also while it keeps a connection' do
      tunnel
      2.times { server.reply(200) }
      connections = with_proxy(url, address: "http://user:a-hidden-text@127.0.0.1:#{proxy.port}")
      2.times { send_one(on: connections) }

      expect(server.requests.map(&:connection)).to eq([1, 1])
      expect(texts_in(connections).grep(/a-hidden-text/)).to eq([])
    end

    it 'does not use a proxy for a host in no_proxy' do
      server.reply(200, 'direct')

      expect(send_one(on: with_proxy(url, no_proxy: 'example.com,0.0.0.0')).body).to eq('direct')
      expect(proxy.requests).to be_empty
    end

    it 'connects directly if the setting is empty' do
      server.reply(200, 'direct')

      expect(send_one(on: with_proxy(url, address: '')).body).to eq('direct')
    end

    it 'says that the proxy refused the password' do
      proxy.reply(407)

      expect { send_one(on: with_proxy(url)) }.to raise_no_reply(:proxy_password, arrived: false)
    end

    it 'takes any other refusal of the proxy, or no answer, for a lost connection' do
      proxy.reply(403)
      proxy.reply(403, headers: { 'X-Note' => "a\rb" })
      proxy.drop

      3.times do
        expect { send_one(on: with_proxy(url)) }.to raise_no_reply(:lost, arrived: false)
      end
    end

    it 'ends at the time limit if the proxy says nothing' do
      proxy.stall(5)

      expect { send_one(on: with_proxy(url), seconds: 0.2) }
        .to raise_no_reply(:timeout, arrived: false)
    end

    it 'closes the connection to a proxy that says nothing' do
      left = left_open('http') do |address|
        send_one(on: with_proxy('https://0.0.0.0:1', address: address), seconds: 0.05)
      end

      expect(left).to eq(0)
    end

    ['http://user:a-hidden-text@proxy.test:80a', 'http://user:a-hidden-text@',
     'https://user:a-hidden-text@proxy.test', 'socks5://user:a-hidden-text@proxy.test',
     'proxy.test:3128', '//proxy.test', "http://proxy.test\u00e9"].each do |address|
      it "refuses the setting #{address}, and does not quote it" do
        expect { send_one(on: with_proxy(url, address: address)) }
          .to raise_no_reply(:proxy_setting, /\Aproxy_setting\z/, arrived: false)
      end
    end
  end

  context 'with an https URL of this machine and a proxy in the environment' do
    %w[localhost 127.0.0.1 [::1] [::ffff:127.0.0.1] pdp.localhost].each do |host|
      it "connects to #{host} directly" do
        free = TCPServer.new('127.0.0.1', 0)
        port = free.addr[1]
        free.close

        expect { send_one(on: with_proxy("https://#{host}:#{port}")) }
          .to raise_no_reply(:lost, arrived: false)
        expect(proxy.requests).to be_empty
      end
    end
  end

  it 'reads the environment of the process, and writes nothing to standard error' do
    server.reply(200, 'direct')
    output = run_ruby(<<~RUBY)
      require 'permit-sdk'
      require 'permit/internal/connections'
      ENV.update('HTTP_PROXY' => 'http://127.0.0.1:1', 'HTTPS_PROXY' => 'http://127.0.0.1:1')
      connections = Permit.const_get('Internal::Connections')
      request = Permit.const_get('Internal::Request')
                      .new(http_method: 'GET', target: '/', headers: {}, body: nil)
      limit = Permit.const_get('Internal::Deadline').new(5)
      puts connections.new(URI('#{server.url('0.0.0.0')}')).exchange(request, limit).body
      begin
        connections.new(URI('https://0.0.0.0:2')).exchange(request, limit)
      rescue Permit.const_get('Internal::NoReply') => e
        puts e.message
      end
    RUBY

    expect(output).to start_with("direct\nErrno::ECONNREFUSED: ").and include('127.0.0.1:1')
    expect(output.lines.size).to eq(2)
  end
end
