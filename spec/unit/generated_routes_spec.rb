# frozen_string_literal: true

require 'json'
require 'permit/generated/routes'
require 'support/subprocess'

RSpec.describe 'Permit::Internal::Routes' do
  include Subprocess

  let(:operations) do
    ir = File.read(File.expand_path('../../api-specs/ir.json', __dir__))
    JSON.parse(ir, symbolize_names: true)[:operations]
  end
  let(:routes) { internal('Routes') }

  def query(route, **filters) = internal('Filters').query(route, filters)

  it 'has a route for each operation of the kit' do
    found = routes.constants.map { |name| routes.const_get(name) }
                  .map { |route| [route.operation, route.http_method, route.path] }

    expect(found)
      .to match_array(operations.map { |route| route.values_at(:name, :http_method, :path) })
  end

  it 'loads without a warning' do
    expect(run_ruby("require 'permit-sdk'; require 'permit/generated/routes'")).to eq('')
  end

  it 'names the routes by service and method, with all that the kit says about them' do
    expect(routes::USERS_ASSIGN_ROLE).to have_attributes(
      operation: 'assign_role_to_user', http_method: 'POST', server: :api, resend: :if_failed,
      path: '/v2/facts/{proj_id}/{env_id}/users/{user_id}/roles',
      except: { 'role' => ['__role_tenant_association', :if_refused] },
      container: '/facts/users/{user_id}/roles', container_only: false, waits: true,
      max_per_page: nil, filters: {}
    )
  end

  it 'knows the server, the pages and the rule to send again' do
    expect(routes::PERMIT_CHECK_URL).to have_attributes(server: :pdp, container_only: true)
    expect(routes::ROLE_ASSIGNMENTS_LIST.max_per_page).to eq(1000)
    expect([routes::API_KEYS_ROTATE_SECRET, routes::USERS_SYNC, routes::ROLES_CREATE].map(&:resend))
      .to eq(%i[never if_failed_or_conflict if_refused])
  end

  it 'has the rules of the filters' do
    expect(query(routes::ROLE_ASSIGNMENTS_LIST, user: %w[jane joe], include_total_count: true))
      .to eq('user' => %w[jane joe], 'include_total_count' => 'true')
    expect(query(routes::USERS_LIST, role: '', include_resource_instance_roles: false))
      .to eq('role' => '')
  end

  it 'has a filter by the name of its keyword' do
    expect(query(routes::API_KEYS_LIST, project: 'app')).to eq('proj_id' => 'app')
  end

  it 'refuses a filter that would list everything' do
    list = routes::ROLE_ASSIGNMENTS_LIST

    expect { query(list, user: nil) }.to raise_error(ArgumentError, /user is nil/)
    expect { query(list, user: []) }.to raise_error(ArgumentError, /user is empty/)
    expect { query(list, user: ['jane', ' ']) }.to raise_error(ArgumentError, /user\[1\] is blank/)
    expect { query(routes::USERS_LIST, search: '') }
      .to raise_error(ArgumentError, 'search is blank. It needs a value.')
  end
end
