# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Url' do
  def url = internal('Url')

  describe '.encode' do
    it 'leaves letters, digits and four other characters' do
      expect(url.encode('aZ09-._~')).to eq('aZ09-._~')
    end

    it 'encodes every other byte, with capital letters' do
      expect(url.encode('*+ /🙂é')).to eq('%2A%2B%20%2F%F0%9F%99%82%C3%A9')
      expect(url.encode((0..127).map(&:chr).join).scan(/%\h\h/).size).to eq(128 - 66)
    end
  end

  describe '.path' do
    it 'fills the braces with encoded keys' do
      path = url.path('/facts/{proj_id}/users/{user_id}',
                      { proj_id: 'app', user_id: 'jane+a@example.com' })

      expect(path).to eq('/facts/app/users/jane%2Ba%40example.com')
    end

    it 'takes a Symbol for a key' do
      expect(url.path('/users/{user_id}', { user_id: :jane })).to eq('/users/jane')
    end

    it 'does not fill braces in a key' do
      expect(url.path('/{a}/{b}', { a: '{b}', b: 'x' })).to eq('/%7Bb%7D/x')
    end

    it 'raises for a key that the SDK forgot' do
      expect { url.path('/users/{user_id}', {}) }.to raise_error(KeyError, /user_id/)
    end
  end

  describe '.key' do
    {
      nil => 'user_id is nil. Use a String.',
      7 => 'user_id is an Integer. Use a String.',
      '' => 'user_id is blank. It needs a value.',
      " \t" => 'user_id is blank. It needs a value.',
      "\u00A0" => 'user_id is blank. It needs a value.',
      'hidden/x' => 'user_id holds a slash.',
      "hidden\n" => 'user_id holds a control character.',
      "hidden\u0085" => 'user_id holds a control character.',
      "hidden\xFF" => 'user_id is not valid UTF-8.',
      '.' => "user_id is or holds a part that is only '.' or '..'.",
      '..' => "user_id is or holds a part that is only '.' or '..'.",
      'hidden\..\x' => "user_id is or holds a part that is only '.' or '..'."
    }.each do |key, message|
      it "refuses #{key.inspect}" do
        expect { url.key(key, 'user_id') }.to raise_error(ArgumentError, message)
      end
    end

    it 'takes other characters, which the encoder takes care of' do
      ['a?b#c', '%2F', 'a;', 'a\b', '...', 'a..b', '%', ' a '].each do |key|
        expect(url.key(key, 'user_id')).to eq(key)
      end
    end

    it 'refuses for a container what it takes for a part of the URL' do
      ['a?b', 'a#b', 'a\b', 'a%2Fb', 'a%2eb', 'a;'].each do |key|
        expect { url.key(key, 'user_id', container: true) }
          .to raise_error(ArgumentError, /\Auser_id holds .* A PDP can take it for another key\.\z/)
      end
      expect(url.key('50% a;b', 'user_id', container: true)).to eq('50% a;b')
    end

    it 'has the rule for a container in a path too' do
      expect { url.path('/users/{user_id}', { user_id: 'a?b' }, container: true) }
        .to raise_error(ArgumentError, /\Auser_id holds/)
    end
  end

  describe '.query' do
    it 'is empty without filters' do
      expect(url.query({})).to eq('')
    end

    it 'encodes names and values, and gives a name for each value of a list' do
      query = url.query({ 'role' => %w[a b&c], 'attr_x y' => '1+1', 'search' => '' })

      expect(query).to eq('?role=a&role=b%26c&attr_x%20y=1%2B1&search=')
    end
  end
end
