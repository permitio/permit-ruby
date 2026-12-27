# frozen_string_literal: true

RSpec.describe Permit::User do
  def from(value) = described_class.from(value, 'user')

  it 'has a key and attributes, and the rest only if it is given' do
    user = described_class.new(key: 'jane', first_name: 'Jane', attributes: { level: 4 })

    expect(user).to have_attributes(key: 'jane', first_name: 'Jane', last_name: nil, email: nil,
                                    attributes: { 'level' => 4 })
    expect(user.dump)
      .to eq('key' => 'jane', 'first_name' => 'Jane', 'attributes' => { 'level' => 4 })
    expect(described_class.new(key: 'jane').attributes).to eq({})
  end

  it 'is made from a key, a Hash or a user' do
    user = described_class.new(key: 'jane')

    expect([from('jane'), from(:jane), from({ key: 'jane' }), from({ 'key' => 'jane' })])
      .to all(eq(user))
    expect(from(user)).to be(user)
  end

  it 'sends the key as it is, also with a colon' do
    expect(from('auth0|jane:7 ').key).to eq('auth0|jane:7 ')
  end

  it 'leaves out a name or an email that is nil' do
    user = described_class.new(key: 'jane', first_name: nil, last_name: nil, email: nil)

    expect(user.dump).to eq('key' => 'jane')
  end

  {
    'user is an Integer. Use a String.' => 7,
    'user is nil. Use a String.' => nil,
    'user is an Array. Use a String.' => ['jane'],
    'User.key is blank. It needs a value.' => " \n",
    'User.key is an Integer. Use a String.' => { key: 7 },
    'User.key is nil. It needs a value.' => { key: nil },
    'User.attributes is nil. Leave it out.' => { key: 'jane', attributes: nil },
    'user: missing keyword: :key' => {},
    'user has the name "key" twice.' => { :key => 'jane', 'key' => 'joe' }
  }.each do |message, value|
    it "says: #{message}" do
      expect { from(value) }.to raise_error(ArgumentError, message)
    end
  end

  it 'refuses a name that is no field, and lists the fields' do
    expect { from({ key: 'jane', mail: 'jane@example.com' }) }.to raise_error(
      ArgumentError, /no field "mail".*key, first_name, last_name, email, attributes/
    )
  end

  it 'prints the key, and no personal data' do
    user = described_class.new(key: 'jane', first_name: 'Private', last_name: 'Private',
                               email: 'Private', attributes: { note: 'Private' })

    expect(user.inspect).to include('#<Permit::User key="jane"').and include('[REDACTED]')
    expect(user.inspect).not_to include('Private')
  end
end
