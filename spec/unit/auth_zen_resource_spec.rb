# frozen_string_literal: true

RSpec.describe Permit::AuthZenResource do
  def load(json) = described_class.load(json, 'the reply')

  it 'sends the tenant as a property, where the PDP reads it' do
    resource = described_class.new(type: 'document', id: 'report-7', tenant: 'acme',
                                   properties: { secret: true })

    expect(resource.dump).to eq('type' => 'document', 'id' => 'report-7',
                                'properties' => { 'tenant' => 'acme', 'secret' => true })
    expect(described_class.new(type: 'document', tenant: 'acme').dump)
      .to eq('type' => 'document', 'properties' => { 'tenant' => 'acme' })
  end

  it 'sends no tenant if there is none' do
    expect(described_class.new(type: 'document').dump).to eq('type' => 'document')
  end

  {
    'AuthZenResource.type holds a colon.' => { type: 'document:report-7' },
    'AuthZenResource.type is blank. It needs a value.' => { type: '' },
    'AuthZenResource.id is blank. It needs a value.' => { id: ' ' },
    'AuthZenResource.id is nil. Leave it out.' => { id: nil },
    'AuthZenResource.tenant is nil. Leave it out.' => { tenant: nil },
    'AuthZenResource.tenant is blank. It needs a value.' => { tenant: '' },
    'AuthZenResource.properties has the name tenant, which the PDP takes for the tenant. Leave ' \
    'it out, and give the tenant as tenant.' => { properties: { tenant: 'acme' } }
  }.each do |message, change|
    it "says: #{message}" do
      expect { described_class.new(type: 'document', **change) }
        .to raise_error(ArgumentError, message)
    end
  end

  describe 'a result of a search' do
    it 'has no tenant, also if the object has an attribute with that name' do
      found = load({ 'type' => 'document', 'id' => 'report-7', 'tenant' => 'acme',
                     'properties' => { 'tenant' => 'acme', 'secret' => true } })

      expect(found).to have_attributes(type: 'document', id: 'report-7', tenant: nil,
                                       properties: { 'secret' => true })
    end

    it 'can get its tenant, and is then a question' do
      found = load({ 'type' => 'document', 'id' => 'report-7' }).with(tenant: 'acme')

      expect(found.dump).to eq('type' => 'document', 'id' => 'report-7',
                               'properties' => { 'tenant' => 'acme' })
    end

    it 'is one object, so it needs an ID' do
      expect { load({ 'type' => 'document' }) }
        .to raise_error(internal('Malformed'), 'the reply.id is missing')
      expect { load({ 'type' => 'document', 'id' => nil }) }
        .to raise_error(internal('Malformed'), 'the reply.id is null')
      expect { load({ 'type' => 'document', 'id' => '' }) }
        .to raise_error(internal('Malformed'), 'the reply.id is blank')
    end

    it 'has a type without a colon, as in a question' do
      expect { load({ 'type' => 'document:a', 'id' => 'a' }) }
        .to raise_error(internal('Malformed'), 'the reply.type holds a colon')
    end
  end

  it 'prints the type and the keys, and no properties' do
    resource = described_class.new(type: 'document', id: 'report-7', tenant: 'acme',
                                   properties: { note: 'Private' })

    expect(resource.inspect).to eq('#<Permit::AuthZenResource type="document", id="report-7", ' \
                                   'tenant="acme", properties=[REDACTED]>')
  end
end
