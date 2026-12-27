# frozen_string_literal: true

require 'pp'

RSpec.describe 'Permit::Internal::Quiet' do
  it 'prints only the class, also for a Data' do
    quiet = internal('Quiet')
    stub_const('Call', Data.define(:key) { include quiet })
    call = Call.new(key: 'a-hidden-text')

    expect(call.inspect).to eq('#<Call>')
    expect(call.to_s).to eq('#<Call>')
    expect(PP.pp([call], +'')).to eq("[#<Call>]\n")
  end
end
