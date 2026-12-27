# frozen_string_literal: true

# Groups two actions of a resource, and gives a role both with one permission. It needs
# PERMIT_API_KEY, and an environment with the role `viewer` and the resource `document`, which has
# the actions `read` and `write`. Take a key that no action or action group of the resource has: the
# example deletes the group again.
#
#     ruby examples/resource_action_groups.rb manage

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'manage')

group = permit.resource_action_groups.create('document', key: key, name: 'Manage',
                                                         actions: %w[read write])
puts "#{group.key} stands for #{group.actions.join(' and ')}"

viewer = permit.roles.assign_permissions('viewer', ["document:#{key}"])
puts "#{viewer.name} has #{viewer.permissions.to_a.sort.join(', ')}"

# The new list replaces the old one, so this takes `write` out of the group.
changed = permit.resource_action_groups.update('document', key, actions: ['read'])
puts "#{changed.key} stands for #{changed.actions.join(' and ')}"

# This also takes the permission away from the role.
permit.resource_action_groups.delete('document', key)
permit.close
