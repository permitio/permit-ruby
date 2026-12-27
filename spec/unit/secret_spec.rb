# frozen_string_literal: true

require 'json'
require 'pp'
require 'yaml'

RSpec.describe Permit::Secret do
  subject(:secret) { described_class.new('a-hidden-text') }

  it 'gives its text only through reveal' do
    expect(secret.reveal).to eq('a-hidden-text')
    expect(secret.reveal).to be_frozen
    expect(secret).to be_frozen
  end

  {
    'inspect' => :inspect.to_proc,
    'to_s' => :to_s.to_proc,
    'a text with it' => ->(secret) { "the secret #{secret}" },
    'pp' => ->(secret) { PP.pp(secret, +'') },
    'pp of an Array with it' => ->(secret) { PP.pp([secret], +'') },
    'JSON' => ->(secret) { JSON.generate([secret]) },
    'as_json' => ->(secret) { secret.as_json(only: ['text']) },
    'to_json' => :to_json.to_proc
  }.each do |form, print|
    it "shows a mark in #{form}" do
      expect(print.call(secret)).to include('[REDACTED]')
      expect(print.call(secret)).not_to include('hidden')
    end
  end

  it 'does not give its text to a tool that reads instance variables' do
    values = secret.instance_variables.map { |name| secret.instance_variable_get(name).inspect }

    expect(values.join).not_to include('hidden')
    expect(secret.to_yaml).not_to include('hidden')
  end

  it 'refuses to be stored, also in another object' do
    [secret, [secret]].each do |object|
      expect { Marshal.dump(object) }.to raise_error(TypeError, /Permit::Secret cannot be stored/)
    end
  end

  it 'is equal to a secret with the same text, and to nothing else' do
    same = described_class.new(:'a-hidden-text')

    expect(secret).to eq(same).and eql(same)
    expect([secret, same].uniq.size).to eq(1)
    expect(secret).not_to eq(described_class.new('another'))
    expect(secret).not_to eq('a-hidden-text')
  end

  it 'refuses what is no text, and does not quote it' do
    expect { described_class.new(nil) }
      .to raise_error(ArgumentError, 'text is nil. Use a String.')
    expect { described_class.new(['a-hidden-text']) }
      .to raise_error(ArgumentError, 'text is an Array. Use a String.')
  end

  it 'does not change when the caller changes the text' do
    text = +'before'
    secret = described_class.new(text)
    text << ' and after'

    expect(secret.reveal).to eq('before')
  end
end
