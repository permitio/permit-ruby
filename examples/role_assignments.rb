# frozen_string_literal: true

# Gives a user a role in a tenant and another one on a single document, and takes both away. It
# needs PERMIT_API_KEY, and an environment with the tenant `default`, the role `viewer`, and the
# resource `document` with the role `editor`. Take a user who exists and does not have the role
# `viewer` in that tenant, because the example removes it.
#
#     ruby examples/role_assignments.rb alice

require 'permit-sdk'

permit = Permit::Client.new
user = ARGV.fetch(0, 'alice')
document = 'document:example-report'

# A role on a document that does not exist also creates the document, in this tenant.
report = permit.role_assignments.bulk_assign(
  [{ user: user, role: 'viewer', tenant: 'default' },
   { user: user, role: 'editor', tenant: 'default', resource_instance: document }]
)
puts "#{report.assignments_created} new role assignments"

permit.role_assignments.all(user: user, tenant: 'default').each do |held|
  puts "#{held.user} is #{held.role} of #{held.resource_instance || held.tenant}"
end

permit.role_assignments.unassign(user: user, role: 'viewer', tenant: 'default')

# Deletes the document with the roles on it.
permit.resource_instances.delete(document)
permit.close
