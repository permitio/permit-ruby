# frozen_string_literal: true

# Adds an action to a resource, and allows it to a role. It needs PERMIT_API_KEY, and an environment
# with the resource `document` and the role `viewer`. Take a key that no action of the resource has:
# the example deletes the action again.
#
#     ruby examples/resource_actions.rb share

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'share')

# The other actions of the resource stay as they are.
action = permit.resource_actions.create('document', key: key, name: 'Share with others',
                                                    attributes: { risk: 'high' })
puts "#{action.key}: #{action.name}"

# Nobody may do a new action until a role or a condition set rule allows it.
viewer = permit.roles.assign_permissions('viewer', ["document:#{key}"])
puts "#{viewer.name} has #{viewer.permissions.to_a.sort.join(', ')}"

permit.resource_actions.all('document', attributes: { risk: 'high' }).each do |found|
  puts "#{found.key} has a high risk"
end

# This also takes the permission away from the role.
permit.resource_actions.delete('document', key)
permit.close
