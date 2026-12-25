# frozen_string_literal: true

RSpec.describe Permit::AuthZenEvaluation do
  let(:fields) do
    { subject: { type: 'user', id: 'jane' }, action: 'read',
      resource: { type: 'document', id: 'report-7', tenant: 'acme' } }
  end

  it 'is made from Hashes or objects' do
    evaluation = described_class.new(**fields)

    expect(evaluation).to have_attributes(
      subject: Permit::AuthZenSubject.new(type: 'user', id: 'jane'), action: 'read',
      resource: Permit::AuthZenResource.new(type: 'document', id: 'report-7', tenant: 'acme'),
      context: {}
    )
    expect(described_class.new(subject: evaluation.subject, action: :read,
                               resource: evaluation.resource)).to eq(evaluation)
  end

  {
    'AuthZenEvaluation.subject is nil. It needs a value.' => { subject: nil },
    'AuthZenEvaluation.action is blank. It needs a value.' => { action: ' ' },
    'AuthZenEvaluation.context is nil. Leave it out.' => { context: nil }
  }.each do |message, change|
    it "says: #{message}" do
      expect { described_class.new(**fields, **change) }.to raise_error(ArgumentError, message)
    end
  end

  it 'prints no context' do
    evaluation = described_class.new(**fields, context: { note: 'Private' })

    expect(evaluation.inspect).to include('id="jane"', 'action="read"', 'tenant="acme"')
      .and end_with('context=[REDACTED]>')
  end
end
