# frozen_string_literal: true

# Creates a role that can read documents, and lets it read folders too. It needs PERMIT_API_KEY, and
# an environment with the resources `document` and `folder`, both with the action `read`. Take a key
# that no role has: the example deletes the role again.
#
#     ruby examples/roles.rb auditor

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'auditor')

# A permission of a tenant role is an action with its resource.
created = permit.roles.create(key: key, name: 'Auditor', permissions: ['document:read'],
                              attributes: { department: 'finance' })
puts "#{created.name} has #{created.permissions.to_a.join(', ')}"

# This adds a permission. An update would replace all of them.
changed = permit.roles.assign_permissions(key, ['folder:read'])
puts "#{changed.name} has #{changed.permissions.to_a.sort.join(', ')}"

permit.roles.all(attributes: { department: 'finance' }).each do |role|
  puts "#{role.key} belongs to finance"
end

# This also takes the role away from the users who have it.
permit.roles.delete(key)
permit.close
