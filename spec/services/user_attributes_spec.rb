# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::UserAttributes do
  include_context 'with a stub server'

  let(:department) { reply_for('userAttributes.get/all') }

  it 'takes a nil description as none for a new attribute, and removes that of an old one' do
    2.times { server.reply(200, department) }
    permit.user_attributes.create(key: 'department', type: :string, description: nil)
    permit.user_attributes.update('department', description: nil)

    expect(asked).to eq(['POST /v2/schema/default/dev/users/attributes',
                         'PATCH /v2/schema/default/dev/users/attributes/department'])
    expect(server.requests.map { |request| JSON.parse(request.body) })
      .to eq([{ 'key' => 'department', 'type' => 'string' }, { 'description' => nil }])
  end

  it 'refuses a key that leads to something else' do
    expect { permit.user_attributes.delete('..') }
      .to raise_error(ArgumentError, /\Aattribute_id /)
    expect(server.requests).to be_empty
  end
end
