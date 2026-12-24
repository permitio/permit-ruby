# frozen_string_literal: true

RSpec.describe Permit::AuthZenDecision do
  def load(json) = described_class.load(json, 'the reply')

  it 'allows, or it does not' do
    expect(load({ 'decision' => true })).to have_attributes(allowed?: true, decision: true)
    expect(load({ 'decision' => false })).to have_attributes(allowed?: false, decision: false)
  end

  it 'has what the PDP adds' do
    expect(load({ 'decision' => false, 'context' => { 'reason' => 'no role' } }).context)
      .to eq('reason' => 'no role')
    expect(load({ 'decision' => false, 'context' => nil }).context).to eq({})
  end

  {
    'is a String' => { 'decision' => 'true' },
    'is an Integer' => { 'decision' => 1 },
    'is null' => { 'decision' => nil },
    'is missing' => { 'context' => {} }
  }.each do |problem, json|
    it "is nothing if the decision #{problem}" do
      expect { load(json) }
        .to raise_error(internal('Malformed'), "the reply.decision #{problem}")
    end
  end

  it 'can be made for a test, but not without a decision' do
    expect(described_class.new(decision: true)).to be_allowed
    expect { described_class.new }.to raise_error(ArgumentError, 'missing keyword: :decision')
    expect { described_class.new(decision: nil) }
      .to raise_error(ArgumentError, 'AuthZenDecision.decision is nil. It needs a value.')
  end

  it 'prints the decision, and not the context' do
    decision = described_class.new(decision: true, context: { note: 'Private' })

    expect(decision.inspect).to eq('#<Permit::AuthZenDecision decision=true, context=[REDACTED]>')
  end
end
