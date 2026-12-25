# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Param' do
  it 'takes one value of any text, if nothing else is said' do
    text = internal('Types')::TEXT

    expect(internal('Param').of(text))
      .to have_attributes(type: text, repeated: false, filled: false, switch: false, wire: nil)
  end
end
