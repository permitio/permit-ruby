# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Types' do
  def types = internal('Types')
  def cast(type, value) = types.const_get(type).cast(value, 'user.x')
  def load(type, json) = types.const_get(type).load(json, 'user.x')

  def refuse_input(message) = raise_error(ArgumentError, message)
  def refuse_reply(message) = raise_error(internal('Malformed'), message)

  describe 'a text' do
    it 'is a frozen copy of a String or a Symbol, in UTF-8' do
      text = +'jane'
      result = cast('TEXT', text)

      expect(result).to eq('jane').and be_frozen
      expect(text).not_to be_frozen
      expect(cast('TEXT', :jane)).to eq('jane')
      expect(cast('TEXT', 'é'.encode('ISO-8859-1')).bytes).to eq('é'.bytes)
    end

    it 'is a plain String, also if the caller has a class of its own' do
      own = Class.new(String) { def to_s = 'other' }

      expect(cast('TEXT', own.new('jane'))).to eq('jane').and be_an_instance_of(String)
    end

    {
      nil => 'user.x is nil. Use a String.',
      true => 'user.x is true. Use a String.',
      7 => 'user.x is an Integer. Use a String.',
      ['hidden'] => 'user.x is an Array. Use a String.',
      "hidden\xFF" => 'user.x is not valid UTF-8.',
      "hidden\xFF".b => 'user.x is not valid UTF-8.',
      "hidden\xFF".dup.force_encoding('Shift_JIS') => 'user.x is not valid UTF-8.'
    }.each do |value, message|
      it "refuses #{value.inspect}, and does not quote it" do
        expect { cast('TEXT', value) }.to refuse_input(message)
      end
    end

    it 'keeps no error of Ruby, which can quote the text' do
      expect { cast('TEXT', "hidden\xFF".b) }.to raise_error(ArgumentError) { |error|
        expect(error.cause).to be_nil
      }
    end

    it 'has to be a text in a reply' do
      expect(load('TEXT', 'jane')).to eq('jane')
      expect { load('TEXT', nil) }.to refuse_reply('user.x is null')
      expect { load('TEXT', 7) }.to refuse_reply('user.x is an Integer')
    end

    it 'can be one that is not blank in a reply' do
      expect(load('FILLED', ' jane')).to eq(' jane')
      ['', " \n", "\u00a0"].each do |blank|
        expect { load('FILLED', blank) }.to refuse_reply('user.x is blank')
      end
      expect { load('FILLED', 7) }.to refuse_reply('user.x is an Integer')
    end
  end

  describe 'the value of an enum' do
    it 'can be one that this version does not know, but not a blank one' do
      expect(cast('ENUM', :number)).to eq('number')
      expect(cast('ENUM', 'a-new-one')).to eq('a-new-one')
      expect(load('ENUM', 'a-new-one')).to eq('a-new-one')
      expect { cast('ENUM', ' ') }.to refuse_input('user.x is blank. It needs a value.')
    end
  end

  describe 'a whole number' do
    it 'has any size, and is no other number' do
      expect(cast('INTEGER', 2**70)).to eq(2**70)
      expect(load('INTEGER', 2**70)).to eq(2**70)
      expect { cast('INTEGER', 1.0) }.to refuse_input('user.x is a Float. Use an Integer.')
      expect { load('INTEGER', 1.0) }.to refuse_reply('user.x is a Float')
    end
  end

  describe 'a boolean' do
    it 'is true or false' do
      expect([cast('BOOLEAN', true), cast('BOOLEAN', false)]).to eq([true, false])
      expect([load('BOOLEAN', true), load('BOOLEAN', false)]).to eq([true, false])
    end

    { nil => 'null', 'true' => 'a String', 1 => 'an Integer', [] => 'an Array',
      {} => 'a Hash' }.each do |json, shown|
      it "is not #{json.inspect} in a reply" do
        expect { load('BOOLEAN', json) }.to refuse_reply("user.x is #{shown}")
      end
    end

    it 'is not an object that says it is equal to true' do
      equal = Class.new { def ==(_other) = true }.new

      expect { cast('BOOLEAN', equal) }.to refuse_input(/\Auser\.x is .* Use true or false\.\z/)
      expect { cast('BOOLEAN', nil) }.to refuse_input('user.x is nil. Use true or false.')
    end
  end

  describe 'a time' do
    it 'is in UTC, also if the reply has no zone' do
      time = load('TIME', '2026-01-02T03:04:05.123456')

      expect(time.iso8601(6)).to eq('2026-01-02T03:04:05.123456Z')
      expect(time).to be_utc.and be_frozen
    end

    it 'counts the zone of a reply, and keeps nine digits' do
      expect(load('TIME', '2026-01-02T03:04:05+02:00')).to eq(Time.utc(2026, 1, 2, 1, 4, 5))
      expect(load('TIME', '2026-01-02T03:04:05z')).to eq(Time.utc(2026, 1, 2, 3, 4, 5))
      expect(load('TIME', '2026-01-02T03:04:05.123456789Z').nsec).to eq(123_456_789)
    end

    it 'does not freeze a time that belongs to the caller' do
      time = Time.utc(2026, 1, 2)
      time.define_singleton_method(:getutc) { self } # As ActiveSupport::TimeWithZone does.

      expect(cast('TIME', time)).to eq(time).and be_frozen
      expect(time).not_to be_frozen
    end

    it 'has no more than 64 characters' do
      expect(load('TIME', "2026-01-02T03:04:05.#{'1' * 43}Z").nsec).to eq(111_111_111)
      ["2026-01-02T03:04:05.#{'1' * 44}Z", "#{'1' * 49}-01-02T03:04:05Z"].each do |text|
        expect { load('TIME', text) }.to refuse_reply('user.x is no time')
      end
    end

    ['2026-01-02', 'hidden', '', '2026-13-02T03:04:05Z', '2026-02-30T03:04:05Z',
     '2026-02-30T03:04:05+02:00', '2026-01-02T24:00:00Z'].each do |text|
      it "is not #{text.inspect}" do
        expect { load('TIME', text) }.to refuse_reply('user.x is no time')
      end
    end

    it 'has to be a Time in a request, and is written with six digits' do
      time = Time.new(2026, 1, 2, 3, 4, 5, '+02:00')

      expect(types::TIME.dump(cast('TIME', time))).to eq('2026-01-02T01:04:05.000000Z')
      expect(time.utc_offset).to eq(7200)
      expect { cast('TIME', '2026-01-02') }.to refuse_input('user.x is a String. Use a Time.')
      expect { load('TIME', 5) }.to refuse_reply('user.x is an Integer')
    end
  end

  describe 'any value' do
    it 'is a frozen copy with text names' do
      value = { level: 4, 'tags' => [:a, nil, true, 1.5, { b: 'c' }] }
      result = cast('ANY', value)

      expect(result).to eq('level' => 4, 'tags' => ['a', nil, true, 1.5, { 'b' => 'c' }])
      expect([result, result['tags'], result['tags'][4], result['tags'][4]['b']]).to all(be_frozen)
      expect(value[:level]).to eq(4)
      expect(value).not_to be_frozen
    end

    it 'has at most 200 levels, so that a circle ends too' do
      deep = ->(levels) { (1..levels).inject(1) { |inner, _| [inner] } }
      circle = []
      circle << circle

      expect(cast('ANY', deep.call(199))).to be_an(Array)
      expect { cast('ANY', deep.call(200)) }.to refuse_input('user.x is nested too deep.')
      expect { cast('ANY', circle) }.to refuse_input('user.x is nested too deep.')
    end

    {
      Time.at(0) => 'a Time', (1..2) => 'a Range', Object => 'a Class', 1r => 'a Rational'
    }.each do |value, shown|
      it "is not #{shown}" do
        expect { cast('ANY', { a: [value] }) }.to refuse_input(
          "user.x holds #{shown}. Use text, a number, true, false, nil, an Array or a Hash."
        )
      end
    end

    it 'has no name twice' do
      expect { cast('ANY', { a: { 'b' => 1, b: 2 } }) }
        .to refuse_input('user.x has the name "b" twice.')
    end

    it 'has no name that is no text' do
      expect { cast('ANY', { 1 => 2 }) }
        .to refuse_input('a name in user.x is an Integer. Use a String.')
    end

    [Float::NAN, Float::INFINITY, -Float::INFINITY].each do |number|
      it "is not #{number}" do
        expect { cast('ANY', [number]) }
          .to refuse_input("user.x holds #{number}, which JSON does not have.")
        expect { cast('STORED', [number]) }
          .to refuse_input("user.x holds #{number}, which JSON does not have.")
      end
    end

    it 'has numbers of up to 64 bits if the API stores it' do
      limits = [-(2**63), (2**64) - 1, -(2.0**63).prev_float, (2.0**64).prev_float]

      expect(cast('STORED', limits)).to eq(limits)
      [-(2**63) - 1, 2**64, -(2.0**63), 2.0**64].each do |number|
        expect { cast('STORED', { n: number }) }.to refuse_input(
          'user.x holds a number outside -2^63 to 2^64-1. Send it as text.'
        )
        expect(cast('ANY', { n: number })).to eq('n' => number)
      end
    end

    it 'is what the reply has' do
      expect(load('ANY', nil)).to be_nil
      expect(load('ANY', { 'a' => 2**70 })).to eq('a' => 2**70)
    end
  end

  describe 'a map' do
    let(:map) { types.map(types::TEXT) }

    it 'has text names, and values of one type' do
      expect(map.cast({ a: :b }, 'headers')).to eq('a' => 'b').and be_frozen
      expect(map.load({ 'a' => 'b' }, 'headers')).to eq('a' => 'b').and be_frozen
      expect(map.dump({ 'a' => 'b' })).to eq('a' => 'b')
    end

    it 'does not name a value, because its name can be personal data' do
      expect { map.cast({ 'jane@example.com' => 1 }, 'headers') }
        .to refuse_input('a value in headers is an Integer. Use a String.')
      expect { map.load({ 'jane@example.com' => 1 }, 'headers') }
        .to refuse_reply('headers.* is an Integer')
    end

    it 'is a Hash' do
      expect { map.cast([], 'headers') }.to refuse_input('headers is an Array. Use a Hash.')
      expect { map.load([], 'headers') }.to refuse_reply('headers is an Array')
    end
  end

  describe 'a list' do
    let(:list) { types.list(types::INTEGER) }

    it 'has values of one type' do
      expect(list.cast([1, 2], 'ids')).to eq([1, 2]).and be_frozen
      expect(list.load([1, 2], 'ids')).to eq([1, 2]).and be_frozen
      expect(list.dump([1, 2])).to eq([1, 2])
    end

    it 'names the place of a wrong value' do
      expect { list.cast([1, 'a'], 'ids') }.to refuse_input('ids[1] is a String. Use an Integer.')
      expect { list.load([1, nil], 'ids') }.to refuse_reply('ids[1] is null')
    end

    it 'is an Array, and not one value' do
      expect { list.cast(1, 'ids') }.to refuse_input('ids is an Integer. Use an Array.')
      expect { list.cast({ a: 1 }, 'ids') }.to refuse_input('ids is a Hash. Use an Array.')
      expect { list.load({}, 'ids') }.to refuse_reply('ids is a Hash')
    end
  end

  describe 'one text or several' do
    it 'is always a list' do
      expect(cast('TEXTS', 'a')).to eq(['a'])
      expect(cast('TEXTS', %i[a b])).to eq(%w[a b])
      expect(load('TEXTS', 'a')).to eq(['a'])
      expect(load('TEXTS', %w[a b])).to eq(%w[a b])
    end

    it 'is written as a list' do
      expect(types::TEXTS.dump(['a'])).to eq(['a'])
    end

    it 'has only texts' do
      expect { cast('TEXTS', nil) }.to refuse_input('user.x is nil. Use a String.')
      expect { cast('TEXTS', ['a', 1]) }
        .to refuse_input('user.x[1] is an Integer. Use a String.')
      expect { load('TEXTS', 1) }.to refuse_reply('user.x is an Integer')
    end
  end

  describe 'a part of a reply' do
    it 'can be one field of an object' do
      roles = types.nested('roles', types.list(types::TEXT))

      expect(roles.load({ 'roles' => ['a'], 'more' => 1 }, 'reply')).to eq(['a'])
      expect { roles.load({}, 'reply') }.to refuse_reply('reply.roles is missing')
      expect { roles.load({ 'roles' => [1] }, 'reply') }
        .to refuse_reply('reply.roles[0] is an Integer')
      expect { roles.load([], 'reply') }.to refuse_reply('reply is an Array')
    end

    it 'can be the items of a plain list, or of a page' do
      rows = types.rows(types::TEXT)

      expect(rows.load(['a'], 'reply')).to eq(['a'])
      expect(rows.load({ 'data' => ['a'], 'total_count' => 9 }, 'reply')).to eq(['a'])
      expect { rows.load({ 'items' => [] }, 'reply') }.to refuse_reply('reply.data is missing')
      expect { rows.load(nil, 'reply') }.to refuse_reply('reply is null')
    end
  end

  describe 'a credential' do
    it 'is a Secret, and its text in a body' do
      secret = cast('SECRET', 'hidden')

      expect(secret).to eq(Permit::Secret.new('hidden'))
      expect(cast('SECRET', secret)).to equal(secret)
      expect(load('SECRET', 'hidden')).to eq(secret)
      expect(types::SECRET.dump(secret)).to eq('hidden')
    end

    it 'is a text' do
      expect { cast('SECRET', 7) }.to refuse_input('user.x is an Integer. Use a String.')
      expect { load('SECRET', 7) }.to refuse_reply('user.x is an Integer')
    end
  end

  describe 'the credential of a proxy config' do
    it 'has a class of its own in a request' do
      secret = Permit::ProxyConfigSecret.basic('jane', 'word')

      expect(cast('PROXY_SECRET', secret)).to equal(secret)
      expect(types::PROXY_SECRET.dump(secret)).to eq('jane:word')
      expect { cast('PROXY_SECRET', 'jane:word') }
        .to refuse_input('user.x is a String. Use a Permit::ProxyConfigSecret.')
    end

    it 'is a text or headers in a reply' do
      expect(load('PROXY_SECRET', 'a').reveal).to eq('a')
      expect(load('PROXY_SECRET', { 'X-Key' => 'a' }).reveal).to eq('X-Key' => 'a')
      expect { load('PROXY_SECRET', nil) }.to refuse_reply('user.x is null')
      expect { load('PROXY_SECRET', { 'X-Key' => 1 }) }.to refuse_reply('user.x.* is an Integer')
    end
  end

  describe '.refuse' do
    it 'gives the value back if no rule is against it' do
      expect(types.refuse('a:b', [:blank], 'key')).to eq('a:b')
      expect(types.refuse([], %i[blank colon], 'key')).to eq([])
    end

    {
      [' ', [:blank]] => 'key is blank. It needs a value.',
      [['a', ''], [:blank]] => 'key is blank. It needs a value.',
      ['a:b', %i[blank colon]] => 'key holds a colon.',
      [[], %i[blank empty]] => 'key is empty. Leave it out.'
    }.each do |(value, rules), message|
      it "refuses #{value.inspect} by #{rules.join(' and ')}" do
        expect { types.refuse(value, rules, 'key') }.to refuse_input(message)
      end
    end

    it 'raises for a rule that does not exist' do
      expect { types.refuse('a', [:short], 'key') }.to raise_error(KeyError, /:short/)
    end
  end
end
