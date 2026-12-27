# frozen_string_literal: true

RSpec.describe Permit::CheckRequest do
  let(:fields) { { user: 'jane', action: :read, resource: 'document:report-7' } }

  it 'takes the short forms of a user and a resource' do
    request = described_class.new(**fields)

    expect(request).to have_attributes(
      user: Permit::User.new(key: 'jane'), action: 'read',
      resource: Permit::Resource.new(type: 'document', key: 'report-7'), context: {}
    )
  end

  it 'takes Hashes and objects too' do
    user = Permit::User.new(key: 'jane')
    request = described_class.new(user: user, action: 'read',
                                  resource: { type: 'document', key: 'report-7' })

    expect(request).to eq(described_class.new(**fields))
  end

  {
    'CheckRequest.user is nil. It needs a value.' => { user: nil },
    'CheckRequest.user is an Integer. Use a String.' => { user: 7 },
    'CheckRequest.action is blank. It needs a value.' => { action: '' },
    'CheckRequest.resource is nil. It needs a value.' => { resource: nil },
    'CheckRequest.context is nil. Leave it out.' => { context: nil },
    'CheckRequest.context is a String. Use a Hash.' => { context: 'web' }
  }.each do |message, change|
    it "says: #{message}" do
      expect { described_class.new(**fields, **change) }.to raise_error(ArgumentError, message)
    end
  end

  it 'prints no context' do
    request = described_class.new(**fields, context: { note: 'Private' })

    expect(request.inspect).to include('key="jane"', 'action="read"', 'type="document"')
      .and end_with('context=[REDACTED]>')
  end
end
