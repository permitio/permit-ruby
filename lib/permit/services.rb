# frozen_string_literal: true

require_relative 'services/access_requests'
require_relative 'services/api_keys'
require_relative 'services/audit_logs'
require_relative 'services/auth_zen'
require_relative 'services/condition_set_rules'
require_relative 'services/condition_sets'
require_relative 'services/elements'
require_relative 'services/elements_configs'
require_relative 'services/environments'
require_relative 'services/groups'
require_relative 'services/pdps'
require_relative 'services/policy_guards'
require_relative 'services/projects'
require_relative 'services/proxy_configs'
require_relative 'services/relationship_tuples'
require_relative 'services/resource_action_groups'
require_relative 'services/resource_actions'
require_relative 'services/resource_attributes'
require_relative 'services/resource_instances'
require_relative 'services/resource_relations'
require_relative 'services/resource_roles'
require_relative 'services/resources'
require_relative 'services/role_assignments'
require_relative 'services/roles'
require_relative 'services/tenants'
require_relative 'services/user_attributes'
require_relative 'services/user_invites'
require_relative 'services/users'

module Permit
  # The services of a {Client}, one for each kind of object in Permit. Get them from the client,
  # such as with {Client#users}.
  module Services
  end
end
