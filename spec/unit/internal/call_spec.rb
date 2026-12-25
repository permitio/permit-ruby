# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Call' do
  let(:route) { internal('Routes')::USERS_GET }

  it 'needs only a route' do
    expect(internal('Call').new(route: route)).to have_attributes(
      keys: {}, query: {}, body: nil, headers: {}, secrets: [], possible_secrets: [], bearer: nil,
      extra_time: 0
    )
  end

  it 'does not print what it holds' do
    call = internal('Call').new(route: route, body: { 'secret' => 'canary' }, secrets: ['canary'])

    expect("#{call.inspect} #{call}").not_to include('canary')
  end
end
