# frozen_string_literal: true

require_relative '../../support/test_authority'
require_relative '../../support/transport'

RSpec.describe 'Permit::Internal::Connections' do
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

    it 'does not take a reply without its end for a whole one' do
      server.cut

      expect { send_one('PUT') }.to raise_no_reply(:lost, arrived: true)
      expect(server.requests.size).to eq(1)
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
      context.max_version = OpenSSL::SSL::TLS1_1_VERSION
      stub_server(tls: context)
    end

    it 'does not speak to it' do
      expect { send_one }.to raise_no_reply(:lost, arrived: false)
      expect(server.requests).to be_empty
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
end
