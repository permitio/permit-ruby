# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Filters' do
  def filters = internal('Filters')

  def query(value, type: 'TEXT', **rules)
    param = internal('Param').of(internal('Types').const_get(type), **rules)
    route = internal('Route').of('list', 'GET', '/', resend: :never, filters: { role: param })
    filters.query(route, { role: value })
  end

  describe '.query' do
    it 'leaves out what the caller did not give' do
      expect(query(Permit::UNSET)).to eq({})
    end

    it 'takes one value' do
      expect(query('editor')).to eq('role' => 'editor')
      expect(query(:editor)).to eq('role' => 'editor')
      expect(query(7, type: 'INTEGER')).to eq('role' => '7')
      expect(query(false, type: 'BOOLEAN')).to eq('role' => 'false')
    end

    it 'takes several values only for a repeated filter' do
      expect(query(%w[a b], repeated: true)).to eq('role' => %w[a b])
      expect(query('a', repeated: true)).to eq('role' => 'a')
      expect { query(%w[a b]) }.to raise_error(ArgumentError, 'role is an Array. Use a String.')
    end

    it 'sends a filter with its name in the request, and names the keyword in an error' do
      expect(query('a', wire: 'role_id')).to eq('role_id' => 'a')
      expect { query(nil, wire: 'role_id') }.to raise_error(ArgumentError, /\Arole is nil/)
    end

    it 'refuses nil, which would list everything' do
      message = 'role is nil, which would list everything. Leave it out.'

      expect { query(nil) }.to raise_error(ArgumentError, message)
      expect { query(nil, repeated: true) }.to raise_error(ArgumentError, message)
      expect { query([nil], repeated: true) }
        .to raise_error(ArgumentError, 'role[0] is nil. Use a String.')
    end

    it 'refuses an empty list, which would list everything' do
      message = 'role is empty, which would list everything. Leave it out.'

      expect { query([], repeated: true) }.to raise_error(ArgumentError, message)
      expect { query([]) }.to raise_error(ArgumentError, message)
    end

    it 'sends a blank text, or refuses it if the filter has to be filled' do
      expect(query('')).to eq('role' => '')
      expect { query(' ', filled: true) }
        .to raise_error(ArgumentError, 'role is blank. It needs a value.')
      expect { query(['a', ''], filled: true, repeated: true) }
        .to raise_error(ArgumentError, 'role[1] is blank. It needs a value.')
    end

    it 'sends a switch only if it is true' do
      expect(query(true, type: 'BOOLEAN', switch: true)).to eq('role' => 'true')
      expect(query(false, type: 'BOOLEAN', switch: true)).to eq({})
    end

    [nil, 'true', 1].each do |value|
      it "refuses #{value.inspect} for a switch" do
        expect { query(value, type: 'BOOLEAN', switch: true) }
          .to raise_error(ArgumentError, /\Arole is .*\. Use true or false\.\z/)
      end
    end

    it 'raises for a filter that the route does not have' do
      route = internal('Route').of('list', 'GET', '/', resend: :never)

      expect { filters.query(route, { role: 'a' }) }.to raise_error(KeyError, /role/)
    end
  end

  describe '.attributes' do
    it 'writes texts, booleans and whole numbers as they are' do
      expect(filters.attributes({ color: 'red', 'on' => false, n: 2**70, s: :a, blank: '' })).to eq(
        'attr_color' => 'red', 'attr_on' => 'false', 'attr_n' => (2**70).to_s, 'attr_s' => 'a',
        'attr_blank' => ''
      )
    end

    it 'gives nothing if the caller gave nothing' do
      expect(filters.attributes(Permit::UNSET)).to eq({})
    end

    {
      nil => 'attributes is nil, which would list everything. Leave it out.',
      {} => 'attributes is empty, which would list everything. Leave it out.',
      'red' => 'attributes is a String. Use a Hash.',
      { ' ' => 'a' } => 'a name in attributes is blank. It needs a value.',
      { 'a' => 1, a: 2 } => 'attributes has the name "a" twice.',
      { a: nil } => 'attributes holds nil. Use text, a number, true or false.',
      { a: ['b'] } => 'attributes holds an Array. Use text, a number, true or false.',
      { a: { b: 1 } } => 'attributes holds a Hash. Use text, a number, true or false.',
      { a: Float::NAN } => 'attributes holds NaN, which the API does not have.',
      { a: -Float::INFINITY } => 'attributes holds -Infinity, which the API does not have.'
    }.each do |value, message|
      it "refuses #{value.inspect}" do
        expect { filters.attributes(value) }.to raise_error(ArgumentError, message)
      end
    end

    # The API stores a decimal as this text.
    {
      1.0 => '1.0', 0.1 => '0.1', -2.5 => '-2.5', 123.456 => '123.456', -0.0 => '0.0',
      1e7 => '10000000.0', 1e15 => '1000000000000000.0', 1e16 => '10000000000000000',
      9_999_999_999_999_998.0 => '9999999999999998.0', 2e23 => "2#{'0' * 23}",
      123_456_789_012_345_680.0 => '123456789012345680', 1.5e-7 => '0.00000015',
      1.25e-5 => '0.0000125', 5e-324 => "0.#{'0' * 323}5", -1e16 => '-10000000000000000'
    }.each do |number, text|
      it "writes #{number} as #{text.length > 40 ? 'all its digits' : text}" do
        expect(filters.attributes({ a: number })).to eq('attr_a' => text)
      end
    end

    it 'writes digits that give the same number again' do
      random = Random.new(1)
      numbers = Array.new(500) { [random.bytes(8)].first.unpack1('D') }.select(&:finite?)

      numbers.each do |number|
        text = filters.attributes({ a: number })['attr_a']
        expect(text).to match(/\A-?\d+(\.\d+)?\z/)
        expect(Float(text)).to eq(number)
      end
    end
  end

  describe '.size' do
    it 'takes a whole number from 1, or nil' do
      expect(filters.size('page', 1)).to eq(1)
      expect(filters.size('per_page', nil)).to be_nil
    end

    { 0 => '0', -1 => '-1', '5' => 'a String', 1.0 => 'a Float' }.each do |value, shown|
      it "refuses #{value.inspect}" do
        expect { filters.size('page', value) }
          .to raise_error(ArgumentError, "page is #{shown}. Use an Integer from 1.")
      end
    end
  end

  describe '.seconds' do
    { 5 => '5', 0 => '0', 1.5 => '1.5', 30.0 => '30', 1e-7 => '0.0000001', 0.1 + 0.2 => '0.3',
      Rational(1, 4) => '0.25' }.each do |value, text|
      it "writes #{value} as #{text}" do
        expect(filters.seconds(value)).to eq(text)
      end
    end
  end
end
