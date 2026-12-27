# frozen_string_literal: true

require 'pp'

RSpec.describe Permit::UserSyncResult do
  it 'says whether the user is new' do
    expect(described_class.new(user: nil, created: true)).to be_created
    expect(described_class.new(user: nil, created: false)).not_to be_created
  end

  it 'does not print the user' do
    result = described_class.new(user: 'canary', created: true)

    expect([result.inspect, result.to_s, result.pretty_inspect.chomp])
      .to all eq('#<Permit::UserSyncResult created=true>')
  end
end
