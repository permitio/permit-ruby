# frozen_string_literal: true

require 'pp'

RSpec.describe Permit::ProxyConfigSecret do
  it 'holds a bearer token' do
    secret = described_class.bearer('a-token')

    expect(secret.mechanism).to eq('Bearer')
    expect(secret.reveal).to eq('a-token')
  end

  it 'holds a user name and a password' do
    secret = described_class.basic('jane', 'a:hidden:word')

    expect(secret.mechanism).to eq('Basic')
    expect(secret.reveal).to eq('jane:a:hidden:word')
  end

  it 'holds headers' do
    secret = described_class.headers('X-Key': 'a', 'X-Other' => 'b')

    expect(secret.mechanism).to eq('Headers')
    expect(secret.reveal).to eq('X-Key' => 'a', 'X-Other' => 'b')
    expect(secret.reveal).to be_frozen
  end

  it 'refuses a user name with a colon, because the server would split it there' do
    expect { described_class.basic('jane:doe', 'x') }
      .to raise_error(ArgumentError, 'username holds a colon.')
  end

  {
    'token' => -> { described_class.bearer(nil) },
    'username' => -> { described_class.basic(1, 'x') },
    'password' => -> { described_class.basic('jane', nil) },
    'headers' => -> { described_class.headers('X-Key') },
    'a value in headers' => -> { described_class.headers('X-Key' => 1) }
  }.each do |name, make|
    it "names #{name} if it has another type" do
      expect { instance_exec(&make) }.to raise_error(ArgumentError, /\A#{name} is /)
    end
  end

  describe '.read' do
    it 'does not know what a text is' do
      expect(described_class.read('jane:word').mechanism).to be_nil
    end

    it 'knows headers' do
      expect(described_class.read({ 'X-Key' => 'a' }).mechanism).to eq('Headers')
    end
  end

  it 'claims no mechanism for the mask of the API, which keeps the stored credential' do
    expect(described_class.bearer('********').mechanism).to be_nil
    expect(described_class.bearer('********').reveal).to eq('********')
  end

  it 'prints no credential, and refuses to be stored' do
    secret = described_class.headers('X-Key' => 'a-hidden-text')

    expect([secret.inspect, secret.to_s, PP.pp(secret, +'')].join).not_to include('hidden')
    expect(secret.inspect).to eq('[REDACTED]')
    expect { Marshal.dump(secret) }.to raise_error(TypeError, /ProxyConfigSecret cannot be stored/)
  end

  it 'is equal to one with the same credential' do
    secret = described_class.basic('jane', 'word')

    expect(secret).to eq(described_class.read('jane:word'))
    expect([secret, described_class.read('jane:word')].uniq.size).to eq(1)
    expect(secret).not_to eq(described_class.bearer('word'))
    expect(secret).not_to eq('jane:word')
  end

  it 'is made only by its named constructors' do
    expect { described_class.new('a', 'Bearer') }.to raise_error(NoMethodError, /private method/)
  end
end
