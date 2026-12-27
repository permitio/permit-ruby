# frozen_string_literal: true

require 'support/subprocess'

RSpec.describe 'Permit::Internal::Json' do
  include Subprocess

  def read(body) = internal('Json').read(body)
  def write(value) = internal('Json').write(value)

  describe '.read' do
    it 'reads integers with every digit' do
      numbers = [(2**53) + 1, (2**63) - 1, (2**64) - 1, 2**200, -(2**63)]

      expect(read("[#{numbers.join(',')}]")).to eq(numbers)
    end

    it 'keeps whole numbers and decimals apart' do
      expect(read('[1.0,1]').map(&:class)).to eq([Float, Integer])
    end

    it 'does not take a text for a boolean' do
      expect(read('"true"')).to eq('true')
    end

    it 'gives values that cannot change, at every depth' do
      value = read('{"a":[{"b":"c"}]}')

      expect(value).to be_frozen
      expect(value['a']).to be_frozen
      expect(value['a'][0]).to be_frozen
      expect(value['a'][0]['b']).to be_frozen
    end

    it 'reads a body in bytes, as the transport gives it, and leaves it alone' do
      body = '{"name":"Zoë 🙂"}'.b.freeze

      expect(read(body)).to eq('name' => 'Zoë 🙂')
      expect(body.encoding).to eq(Encoding::BINARY)
    end

    {
      'a name twice' => '{"allow":true,"allow":false}',
      'a name twice at depth' => '[{"a":{"b":1,"b":1}}]',
      'a name twice, once with an escape' => '{"allow":true,"\u0061llow":false}',
      'NaN' => '[NaN]',
      'Infinity' => 'Infinity',
      'a text after the end' => '{"allow":true} x',
      'two values' => 'true false',
      'a comment' => '/* a */ true',
      'a comment to the end of the line' => 'true // a',
      'a capital literal' => 'True',
      'a line break in a text' => "\"a\nb\"",
      'a wrong escape' => '"\x"',
      'a comma at the end' => '[1,]',
      'half a surrogate pair' => '"\ud800"',
      'a byte order mark' => "\uFEFFtrue",
      'only blanks' => ' ',
      'too many levels' => ('[' * 222) + (']' * 222)
    }.each do |what, body|
      it "refuses #{what}" do
        expect { read(body) }.to raise_error(internal('Malformed'), 'the body is not JSON')
      end
    end

    it 'refuses the second half of a surrogate pair alone' do
      expect { read('"\udc00"') }.to raise_error(internal('Malformed'))
      expect { read('{"\udc00":1}') }.to raise_error(internal('Malformed'))
    end

    it 'refuses a number that no Float holds, at every depth' do
      ['1e999', '{"a":[{"b":-1e999}]}', '[1e400000000]'].each do |body|
        expect { read(body) }.to raise_error(internal('Malformed'), 'a number is too large')
      end
    end

    it 'reads a number of 1000 digits' do
      ones = '1' * 1000

      expect(read("[#{ones},-#{ones}]")).to eq([ones.to_i, -ones.to_i])
    end

    {
      'alone' => '%s',
      'below zero' => '-%s',
      'as a fraction' => '0.%s',
      'at depth' => '{"a":[{"b":%s}]}',
      'behind a quotation mark in a text' => '{"a":"\"","b":%s}',
      'behind a backslash in a text' => '{"a":"\\\\","b":%s}'
    }.each do |where, body|
      it "refuses a number of more than 1000 digits #{where}" do
        expect { read(format(body, '7' * 1001)) }
          .to raise_error(internal('Malformed'), 'a number has too many digits')
      end
    end

    it 'reads a text of more than 1000 digits' do
      digits = '7' * 1001
      value = { digits => [digits, "\"#{digits}", "\\#{digits}", "é#{digits}\\"] }

      expect(read(write(value))).to eq(value)
    end

    it 'refuses an empty body' do
      expect { read('') }.to raise_error(internal('Malformed'), 'the body is empty')
    end

    it 'refuses bytes that are not UTF-8' do
      expect { read("\"a\xFF\"".b) }.to raise_error(internal('Malformed'), 'the body is not UTF-8')
    end

    it 'reads 220 levels' do
      expect(read(('[' * 220) + (']' * 220))).to be_an(Array)
    end

    it 'does not keep the error of the library, which quotes the body' do
      expect { read('{"password": hidden}') }.to raise_error(internal('Malformed')) { |error|
        expect(error.cause).to be_nil
        expect(error.full_message).not_to include('hidden')
      }
    end
  end

  describe '.write' do
    it 'writes integers with every digit' do
      expect(write([(2**63) - 1, (2**64) - 1])).to eq('[9223372036854775807,18446744073709551615]')
    end

    it 'writes null, texts and names' do
      expect(write({ 'a' => [nil, true, 1.5, "\"\n🙂"] })).to eq('{"a":[null,true,1.5,"\"\n🙂"]}')
    end

    {
      'NaN' => [Float::NAN],
      'bad UTF-8' => ["a-hidden-text\xFF"],
      'too many levels' => (1..230).inject('a-hidden-text') { |inner, _| [inner] },
      'a name twice' => { 'a' => 'a-hidden-text', a: 2 }
    }.each do |what, value|
      it "refuses #{what}, and does not quote the value" do
        expect { write(value) }.to raise_error(ArgumentError) { |error|
          expect(error.cause).to be_nil
          expect(error.message).not_to include('hidden')
        }
      end
    end

    it 'refuses an object that is no JSON' do
      expect { write([Time.now]) }.to raise_error(ArgumentError, 'a Time is no JSON')
    end
  end

  it 'does not depend on what an application does to JSON' do
    output = run_ruby(<<~RUBY)
      require 'permit-sdk'
      module Boom; def to_json(*) = raise('changed'); end
      [Hash, Array, String, Integer, NilClass].each { |type| type.prepend(Boom) }
      JSON.singleton_class.prepend(Module.new { def parse(*) = { 'allow' => true } })
      json = Permit.const_get('Internal::Json')
      print json.write({ 'a' => ['b', 1, nil] }), json.read('{"allow":false}')['allow']
    RUBY

    expect(output).to eq('{"a":["b",1,null]}false')
  end

  describe 'the check of the library when it is loaded' do
    # Loads the SDK with a parser that takes the text of the block.
    def load_with(parser)
      run_ruby(<<~RUBY)
        require 'json'
        #{parser}
        begin
          require 'permit-sdk'
        rescue LoadError => error
          print error.message
        end
      RUBY
    end

    let(:refusal) do
      /\Apermit-sdk needs json 2\.21\.2 or later\. The json that is loaded is [\d.]+\.\z/
    end

    it 'refuses one that takes a name twice' do
      parser = 'JSON::Coder.prepend(Module.new { ' \
               'def load(text, *) = text.include?("/**/") ? super : {} })'

      expect(load_with(parser)).to match(refusal)
    end

    it 'refuses one that takes a comment' do
      parser = 'JSON::Coder.prepend(Module.new { ' \
               'def load(text, *) = text.include?("/**/") ? {} : super })'

      expect(load_with(parser)).to match(refusal)
    end

    it 'refuses one that is so old that it has no JSON::Coder' do
      expect(load_with('JSON.send(:remove_const, :Coder)')).to match(refusal)
    end
  end
end
