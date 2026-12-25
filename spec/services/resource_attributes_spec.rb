# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::ResourceAttributes do
  include_context 'with a stub server'

  let(:pages) { reply_for('resourceAttributes.get/all') }

  it 'takes the type as a constant, a String or a Symbol, and no blank one' do
    [Permit::Models::AttributeType::NUMBER, 'number', :number].each do |type|
      server.reply(200, pages)
      permit.resource_attributes.create('document', key: 'pages', type: type, description: nil)
    end

    expect(server.requests.map { |request| JSON.parse(request.body) })
      .to all(eq('key' => 'pages', 'type' => 'number'))
    expect { permit.resource_attributes.create('document', key: 'pages', type: ' ') }
      .to raise_error(ArgumentError, 'ResourceAttributeCreate.type is blank. It needs a value.')
  end

  it 'refuses a key that would delete the resource in place of the attribute' do
    expect { permit.resource_attributes.delete('document', '..') }
      .to raise_error(ArgumentError, /\Aattribute_id /)
    expect(server.requests).to be_empty
  end
end
