# frozen_string_literal: true

# Saves a user when they log in, and gives them a role in a tenant. It needs PERMIT_API_KEY, and an
# environment with the tenant `default` and the role `viewer`. Take a key that no real user has: the
# example changes the user, and deletes one that it created.
#
#     ruby examples/users.rb carol

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'carol')

# Creates the user, or updates the one with this key.
saved = permit.users.sync(key: key, email: "#{key}@example.com", attributes: { team: 'sales' })
puts saved.created? ? "#{key} is new" : "#{key} is back"

# The same assignment a second time changes nothing.
permit.users.assign_role(key, role: 'viewer', tenant: 'default')
permit.users.get_assigned_roles(key).each { |held| puts "#{held.role} in #{held.tenant}" }

# Only what the update names changes. New attributes replace all old ones.
changed = permit.users.update(key, attributes: { team: 'support' })
puts "#{changed.email} is in #{changed.attributes['team']}"

permit.users.delete(key) if saved.created?
permit.close
