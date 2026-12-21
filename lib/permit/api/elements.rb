# frozen_string_literal: true

require 'permit/api/base'

# Create a Permit Elements session for a user within a tenant.
class ElementsApi < PermitBaseApi
  def login_as(user_id, tenant_id)
    login = OpenapiClient::UserLoginRequestInput.new(user_id: user_id, tenant_id: tenant_id)
    client.elements_login_as(login)
  end
end
