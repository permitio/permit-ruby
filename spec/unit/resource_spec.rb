# frozen_string_literal: true

RSpec.describe Permit::Resource do
  def from(value) = described_class.from(value, 'resource')

  it 'has a type, and the rest only if it is given' do
    resource = described_class.new(type: 'document', key: 'report-7', tenant: 'acme',
                                   attributes: { secret: true }, context: { from: 'web' })

    expect(resource.dump).to eq('type' => 'document', 'key' => 'report-7', 'tenant' => 'acme',
                                'attributes' => { 'secret' => true },
                                'context' => { 'from' => 'web' })
    expect(described_class.new(type: 'document'))
      .to have_attributes(key: nil, tenant: nil, attributes: {}, context: {})
  end

  {
    'document' => { type: 'document' },
    :document => { type: 'document' },
    'document:report-7' => { type: 'document', key: 'report-7' },
    'document:2026:report-7' => { type: 'document', key: '2026:report-7' },
    'document: report ' => { type: 'document', key: ' report ' }
  }.each do |text, fields|
    it "reads #{text.inspect} as #{fields}" do
      expect(from(text)).to eq(described_class.new(**fields))
    end
  end

  it 'is made from a Hash or a resource too' do
    resource = described_class.new(type: 'document', key: 'a:b')

    expect(from({ 'type' => 'document', key: 'a:b' })).to eq(resource)
    expect(from(resource)).to be(resource)
  end

  {
    'resource is an Integer. Use a String.' => 7,
    'resource is nil. Use a String.' => nil,
    'Resource.type is blank. It needs a value.' => ':report-7',
    'Resource.key is blank. It needs a value.' => 'document:',
    'Resource.key is blank. It needs a value. ' => { type: 'document', key: ' ' },
    'Resource.type holds a colon.' => { type: 'document:report-7' },
    'Resource.key is nil. Leave it out.' => { type: 'document', key: nil },
    'Resource.tenant is nil. Leave it out.' => { type: 'document', tenant: nil },
    'Resource.tenant is blank. It needs a value.' => { type: 'document', tenant: '' },
    'Resource.key is an Integer. Use a String.' => { type: 'document', key: 7 },
    'resource: missing keyword: :type' => { key: 'report-7' }
  }.each do |message, value|
    it "says: #{message} (#{value.inspect})" do
      expect { from(value) }.to raise_error(ArgumentError, message.strip)
    end
  end

  it 'refuses a name that is no field, and lists the fields' do
    expect { from({ type: 'document', owner: 'acme' }) }.to raise_error(
      ArgumentError, /no field "owner".*type, key, tenant, attributes, context/
    )
  end

  it 'prints the type and the keys, and no attributes and no context' do
    resource = described_class.new(type: 'document', key: 'report-7', tenant: 'acme',
                                   attributes: { note: 'Private' }, context: { note: 'Private' })

    expect(resource.inspect).to eq('#<Permit::Resource type="document", key="report-7", ' \
                                   'tenant="acme", attributes=[REDACTED], context=[REDACTED]>')
  end
end
