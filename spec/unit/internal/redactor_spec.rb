# frozen_string_literal: true

require 'timeout'

RSpec.describe 'Permit::Internal::Redactor' do
  let(:key) { 'canary-canary-canary' }

  def redactor(*secrets) = internal('Redactor').new(secrets)
  def clean(text, *secrets) = redactor(*secrets).clean(text)
  def clean_json(value, *secrets) = redactor(*secrets).clean_json(value)

  describe '#clean' do
    {
      'bad key canary-canary-canary!' => 'bad key [REDACTED]!',
      'another permit_key_AbC-1_2 here' => 'another [REDACTED] here',
      'Authorization: Bearer abc.def then' => 'Authorization: [REDACTED] then',
      'authorization=abc then' => 'authorization=[REDACTED] then',
      'Authorization: Basic dXNlcjpwYXNz then' => 'Authorization: [REDACTED] then',
      '{"authorization": ["Basic dXNlcjpwYXNz"]}' => '{"authorization": ["[REDACTED]"]}',
      "{'authorization': 'Basic dXNlcjpwYXNz'}" => "{'authorization': '[REDACTED]'}",
      'Authorization: Token abc.def then' => 'Authorization: [REDACTED] then',
      'Authorization: canary-canary-canary-more then' => 'Authorization: [REDACTED] then',
      'authorization=Api-Key abc then' => 'authorization=[REDACTED] then',
      'the bearer token is not valid' => 'the bearer [REDACTED] is not valid',
      'the token is not valid' => 'the token is not valid',
      'basic access was denied' => 'basic access was denied',
      'invalid header value Bearer abc then' => 'invalid header value Bearer [REDACTED] then',
      'user alice was not found' => 'user alice was not found'
    }.each do |text, shown|
      it "makes #{shown.inspect} of #{text.inspect}, and does not change that again" do
        expect(clean(text, key)).to eq(shown)
        expect(clean(shown, key)).to eq(shown)
      end
    end

    it 'finds a secret inside a JSON text, inside a URL and over a line break' do
      expect(clean('is "a\\"b/ c" here', 'a"b/ c')).to eq('is "[REDACTED]" here')
      expect(clean('?t=a%22b%2F%20c', 'a"b/ c')).to eq('?t=[REDACTED]')
      expect(clean("is a\npass\r\nword", 'a pass word')).to eq('is [REDACTED]')
      expect(clean('a pass\\nword b', "pass\nword")).to eq('a [REDACTED] b')
    end

    it 'leaves no part of a secret that has another one in it' do
      expect(clean('password-1, password', 'password', 'password-1'))
        .to eq('[REDACTED], [REDACTED]')
    end

    it 'keeps the spaces if a secret is only a control character' do
      expect(clean('a b', "\0", ' ', '')).to eq('a b')
    end

    it 'puts everything on one line' do
      expect(clean("a\r\nb\u2028c\u0000d\n")).to eq('a b c d')
    end

    it 'cuts a long text only after the secrets are out' do
      expect(clean('x' * 1024)).to eq('x' * 1024)
      expect(clean('é' * 1025)).to eq("#{'é' * 1021}...")
      expect(clean("#{'x' * 1010}#{key}#{'y' * 100}", key)).to eq("#{'x' * 1010}[REDACTED]y...")
    end

    it 'reads bytes that are no text' do
      expect(clean("a\xFFb".b)).to eq("a\uFFFDb")
      expect(clean("gr\u00FC\u00DFe".b)).to eq("gr\u00FC\u00DFe")
    end
  end

  describe '#clean_json' do
    it 'cleans every text and every name' do
      expect(clean_json({ 'pw7' => 'is pw7', 'a' => [{ 'b' => "x\npw7" }], 'n' => nil }, 'pw7'))
        .to eq('[REDACTED]' => 'is [REDACTED]', 'a' => [{ 'b' => 'x [REDACTED]' }], 'n' => nil)
    end

    [1_234_567_000, -1_234_567_000, 1_234_567_000.5, 91_234_567_000, 1.234567e29].each do |number|
      it "hides #{number}, which has the digits of a secret" do
        expect(clean_json([number, 5, 1.5, true], '1234567000')).to eq(['[REDACTED]', 5, 1.5, true])
      end
    end

    ['Authorization', 'authorization ', 'HTTP_AUTHORIZATION', 'Proxy-Authorization',
     'Authorization:', "'Authorization'", "Authorization\0"].each do |name|
      it "hides the value under #{name.inspect}" do
        shown = clean_json({ name => { 'a' => 'opaque' }, 'b' => 1 })

        expect(shown.values).to eq(['[REDACTED]', 1])
      end
    end

    it 'freezes a copy, and leaves the value alone' do
      value = { 'a' => [+'x'] }
      copy = clean_json(value)

      expect([copy, copy['a'], copy['a'][0]]).to all be_frozen
      expect(value).not_to be_frozen
    end

    it 'cuts what is nested too deep' do
      nested = ->(depth, inner) { depth.times.reduce(inner) { |value, _| [value] } }

      expect(clean_json(nested.call(50, 1))).to eq(nested.call(50, 1))
      expect(clean_json(nested.call(51, 1))).to eq(nested.call(50, '...'))
      expect(clean_json(nested.call(50, {}))).to eq(nested.call(50, '...'))
    end

    it 'leaves out the last entries if there are too many, and never a part of one' do
      report = { 'code' => 'A', 'message' => 'x' * 200 }
      shown = clean_json({ 'reports' => [report] * 3000, 'later' => 1 })

      expect(shown.keys).to eq(['reports'])
      expect(shown['reports'].size).to be_between(200, 400)
      expect(shown['reports'].uniq).to eq([report])
      expect(clean_json([[]] * 200_000).size).to be < 40_000
    end
  end

  # Each of these is a mebibyte, which is the most that is read of an error reply.
  {
    'small lists' => [[]] * 350_000,
    'numbers' => [1.5e9] * 170_000,
    'spaces after bearer' => ["bearer#{' ' * 500_000}"] * 2,
    'spaces after authorization' => ["authorization#{' ' * 500_000}x"] * 2,
    'quotes after authorization' => ["authorization:#{"'" * 500_000},"] * 2,
    'spaces after token' => ["authorization: token#{' ' * 500_000},"] * 2,
    'many schemes' => ['bearer ' * 70_000] * 2,
    'many authorizations' => ['authorization: ' * 30_000] * 2,
    'a long name' => [{ "authorization#{' ' * 500_000}x" => 1 }] * 2,
    'many secrets' => ['s3' * 250_000] * 2,
    'line breaks' => ["\n" * 500_000] * 2
  }.each do |what, value|
    it "cleans a large reply with #{what} in a short time", :unhooked do
      expect { Timeout.timeout(5) { clean_json(value, 's3', 's') } }.not_to raise_error
    end
  end

  it 'takes only a long text for a secret where the caller does not know' do
    expect(internal('Redactor').long(%w[1234567 12345678])).to eq(%w[12345678])
  end

  it 'also takes a credential without its scheme for a secret' do
    given = ['Bearer a b', "basic\tc ", ' TOKEN d', 'Bearer ', 'bearer-e', 'x Bearer f']

    expect(internal('Redactor').with_bare(given)).to eq([*given, 'a b', 'c', 'd'])
  end
end
