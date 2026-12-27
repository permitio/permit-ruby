# frozen_string_literal: true

# Guards a project, locks a permission in all of its environments, and deletes the guard scope
# again. Policy guards are early access. It needs a PERMIT_API_KEY of an organization with admin
# access, and the organization has no guard scope yet. The argument is the key of a project whose
# environments have the role `viewer`, and the resource `document` with the action `read`.
#
# Take a project for tests: the permission stays in its environments when the scope is deleted.
#
#     ruby examples/policy_guards.rb example-shop

require 'permit-sdk'

permit = Permit::Client.new
guards = permit.policy_guards
projects = [{ project_id: ARGV.fetch(0, 'example-shop') }]
scope = guards.create_scope(key: 'example-guard', policy_guard_scope_details: projects)

begin
  task = guards.create_rule(scope.key, resource_key: 'document', action_key: 'read',
                                       role_key: 'viewer', is_allowed: true, wait: 10)
  # A task that failed raises nothing. One that is not done yet has the status processing.
  puts "The task: #{task.status} #{task.error&.message}"

  guards.all_rules(scope.key).each do |rule|
    may = rule.is_allowed ? 'may' : 'may not'
    puts "#{rule.role_key} #{may} #{rule.action_key} a #{rule.resource_key}"
  end
ensure
  guards.delete_scope(scope.key)
  permit.close
end
