# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Field' do
  it 'is an optional field that takes no nil, if nothing else is said' do
    text = internal('Types')::TEXT

    expect(internal('Field').of('key', text)).to have_attributes(
      wire: 'key', type: text, required: false, nullable: false, null: nil, default: nil,
      redacted: false, refuses: []
    )
  end

  it 'refuses a rule that does not exist' do
    expect { internal('Field').of('key', internal('Types')::TEXT, clears: true) }
      .to raise_error(ArgumentError, /unknown keyword: :clears/)
  end
end
