# frozen_string_literal: true

RSpec.describe 'Permit::Internal::Route' do
  it 'goes to the API, if nothing else is said' do
    route = internal('Route').of('get_user', 'GET', '/users/{user_id}', resend: :if_failed)

    expect(route).to have_attributes(
      operation: 'get_user', http_method: 'GET', path: '/users/{user_id}', server: :api,
      resend: :if_failed, except: {}, container: nil, container_only: false, waits: false,
      max_per_page: nil, filters: {}
    )
  end

  it 'has to say whether the request can be sent again' do
    expect { internal('Route').of('get_user', 'GET', '/users') }
      .to raise_error(ArgumentError, /missing keyword: :resend/)
  end

  it 'can be turned to another server' do
    route = internal('Route').of('get_user', 'GET', '/a', resend: :never, container: '/b')

    expect(route.with(server: :pdp, path: route.container)).to have_attributes(
      server: :pdp, path: '/b', operation: 'get_user', resend: :never
    )
  end
end
