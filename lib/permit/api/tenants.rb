# frozen_string_literal: true

require 'permit/api/base'

# Read tenants in the API key's environment.
class TenantsApi < PermitBaseApi
  def get(tenant_key)
    scope = lazy_load_context
    client.get_tenant(scope.project_id, scope.environment_id, tenant_key)
  end
end
