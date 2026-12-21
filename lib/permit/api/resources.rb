# frozen_string_literal: true

require 'permit/api/base'

# Read resources in the API key's environment.
class ResourcesApi < PermitBaseApi
  def get(resource_key)
    scope = lazy_load_context
    client.get_resource(scope.project_id, scope.environment_id, resource_key)
  end
end
