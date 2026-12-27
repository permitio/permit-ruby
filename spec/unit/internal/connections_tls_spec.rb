# frozen_string_literal: true

require 'tmpdir'
require_relative '../../support/subprocess'
require_relative '../../support/test_authority'
require_relative '../../support/transport'

RSpec.describe 'Permit::Internal::Connections' do
  include Subprocess

  include_context 'with connections'

  let(:authority) { TestAuthority.new }
  let(:connections) { connect(server.url('localhost'), store: authority.store) }

  context 'with an https URL' do
    let(:server) { stub_server(tls: authority.server_context('DNS:localhost')) }

    it 'trusts the authorities that it gets, and uses a connection again' do
      server.always { |request| [200, request.target] }

      expect(Array.new(3) { |number| send_one('GET', "/#{number}").body }).to eq(%w[/0 /1 /2])
      expect(server.requests.map(&:connection)).to eq([1, 1, 1])
    end

    it 'does not trust an authority that the system does not know' do
      expect { send_one(on: connect(server.url('localhost'))) }
        .to raise_no_reply(:lost, /certificate verify failed/, arrived: false)
      expect(server.requests).to be_empty
    end

    it 'does not speak to a server with the certificate of another host' do
      other = stub_server(tls: authority.server_context('DNS:other.test'))

      [server.url('127.0.0.1'), other.url('localhost')].each do |url|
        expect { send_one(on: connect(url, store: authority.store)) }
          .to raise_no_reply(:lost, /certificate/, arrived: false)
      end
      expect(server.requests + other.requests).to be_empty
    end

    it 'does not read a head of more than 1 MiB' do
      server.reply(200, headers: { 'X-Long' => 'x' * 2 * 1024 * 1024 })

      expect { send_one }.to raise_no_reply(:lost, /longer than 1 MiB/, arrived: true)
    end

    it 'lets an application end a call at once in the middle of a chunk' do
      server.stall_in_chunk

      took = seconds do
        expect { Timeout.timeout(0.2) { send_one(seconds: 3) } }.to raise_error(Timeout::Error)
      end
      expect(took).to be < 2
    end

    it 'does not take a reply without its end for a whole one' do
      server.cut
      server.stall(0, "HTTP/1.1 200 OK\r\n") # The empty line behind the headers is missing.

      2.times { expect { send_one('PUT') }.to raise_no_reply(:lost, arrived: true) }
      expect(server.requests.size).to eq(2)
    end

    it 'leaves the connection of the parent alone in a forked process' do
      server.always { [200] }
      send_one
      pid = fork do
        send_one
        connections.close
        exit!(0)
      end

      expect(Process.wait2(pid).last).to be_success
      send_one
      expect(server.requests.map(&:connection)).to eq([1, 2, 1])
    end
  end

  context 'with a server that knows only TLS 1.1' do
    let(:server) do
      context = authority.server_context('DNS:localhost')
      context.security_level = 0
      context.min_version = context.max_version = OpenSSL::SSL::TLS1_1_VERSION
      stub_server(tls: context)
    end
    # The settings of a system that allows old versions.
    let(:settings) { <<~CONF }
      openssl_conf = all
      [all]
      ssl_conf = tls
      [tls]
      system_default = old
      [old]
      MinProtocol = TLSv1
      CipherString = DEFAULT:@SECLEVEL=0
    CONF

    # Runs code in a process of its own, because OpenSSL reads its settings only once.
    def run_with_settings(code)
      Dir.mktmpdir do |folder|
        env = { 'OPENSSL_CONF' => "#{folder}/openssl.cnf", 'SSL_CERT_FILE' => "#{folder}/ca.pem" }
        File.write(env['OPENSSL_CONF'], settings)
        File.write(env['SSL_CERT_FILE'], authority.certificate.to_pem)
        run_ruby(code, env: env)
      end
    end

    it 'does not speak to it, also if OpenSSL would' do
      server.reply(200, 'an old version')
      output = run_with_settings(<<~RUBY)
        require 'permit-sdk'
        url = URI('#{server.url('localhost')}')
        old = { use_ssl: true, min_version: OpenSSL::SSL::TLS1_1_VERSION }
        puts Net::HTTP.start(url.host, url.port, **old) { |http| http.get('/').body }
        begin
          Permit::Client.new(api_key: 'a-key', api_url: url.to_s, max_retries: 0).projects.list
        rescue Permit::ConnectionError => e
          puts e.message
        end
      RUBY

      expect(output).to match(/\Aan old version\nlist_projects: .*OpenSSL::SSL::SSLError/)
      expect(server.requests.size).to eq(1)
    end
  end

  it 'ends at the time limit if the server says nothing in the handshake' do
    silent = TCPServer.new('127.0.0.1', 0) # Nobody accepts, so nobody reads.
    waiting = connect("https://localhost:#{silent.addr[1]}", store: authority.store)
    taken = seconds do
      expect { send_one(on: waiting, seconds: 0.2) }.to raise_no_reply(:timeout, arrived: false)
    end

    expect(taken).to be_between(0.2, 2)
  ensure
    silent.close
  end

  it 'closes a connection whose handshake takes too long' do
    left = left_open('https') { |url| send_one(on: connect(url), seconds: 0.05) }

    expect(left).to eq(0)
  end

  it 'closes a connection if an application ends the call in the handshake' do
    left = left_open('https', raise_error(Timeout::Error, 'execution expired')) do |url|
      Timeout.timeout(0.05) { send_one(on: connect(url)) }
    end

    expect(left).to eq(0)
  end

  it 'closes a connection if an application kills the thread in the handshake' do
    left = left_open('https', raise_error(KeyError)) do |url|
      thread = Thread.new { send_one(on: connect(url)) }
      sleep(0.05)
      thread.kill.join
      raise KeyError
    end

    expect(left).to eq(0)
  end
end
