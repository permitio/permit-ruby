# frozen_string_literal: true

RSpec.describe Permit::AuthZenSubject do
  it 'has a type, an ID and properties' do
    subject = described_class.new(type: :user, id: 'auth0|jane', properties: { level: 4 })

    expect(subject.dump)
      .to eq('type' => 'user', 'id' => 'auth0|jane', 'properties' => { 'level' => 4 })
    expect(described_class.new(type: 'user', id: 'jane').properties).to eq({})
  end

  it 'is no text, because AuthZEN asks for the type' do
    expect { described_class.from('jane', 'subject') }.to raise_error(
      ArgumentError, 'subject is a String. Use a Hash or a Permit::AuthZenSubject.'
    )
  end

  {
    'AuthZenSubject.type is blank. It needs a value.' => { type: ' ' },
    'AuthZenSubject.id is blank. It needs a value.' => { id: '' },
    'AuthZenSubject.id is an Integer. Use a String.' => { id: 7 },
    'AuthZenSubject.id is nil. It needs a value.' => { id: nil },
    'AuthZenSubject.properties is nil. Leave it out.' => { properties: nil }
  }.each do |message, change|
    it "says: #{message}" do
      expect { described_class.new(type: 'user', id: 'jane', **change) }
        .to raise_error(ArgumentError, message)
    end
  end

  it 'prints the type and the ID, and no properties' do
    subject = described_class.new(type: 'user', id: 'jane', properties: { email: 'Private' })

    expect(subject.inspect)
      .to eq('#<Permit::AuthZenSubject type="user", id="jane", properties=[REDACTED]>')
  end
end
