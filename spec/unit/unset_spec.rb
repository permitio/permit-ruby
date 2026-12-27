# frozen_string_literal: true

RSpec.describe 'Permit::UNSET' do
  it 'is no nil, and says what it is' do
    expect(Permit::UNSET).not_to be_nil
    expect(Permit::UNSET).to be_frozen
    expect(Permit::UNSET.inspect).to eq('Permit::UNSET')
    expect("#{Permit::UNSET}").to eq('Permit::UNSET') # rubocop:disable Style/RedundantInterpolation
  end
end
