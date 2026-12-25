# frozen_string_literal: true

# Invites a person to a tenant, and makes them a user when they accept. It needs PERMIT_API_KEY, and
# an environment with the tenant `default` and the role `viewer`. Take a key that no real user has:
# the example gives the user the role, and deletes a user that it created.
#
#     ruby examples/user_invites.rb example-carol

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'example-carol')

# An invite takes the IDs of the role and the tenant, and not their keys.
role = permit.roles.get('viewer')
tenant = permit.tenants.get('default')
invite = permit.user_invites.create(email: "#{key}@example.com", key: key, role_id: role.id,
                                    tenant_id: tenant.id, status: 'pending')
begin
  # An update has to name every field, so take those that stay from the invite.
  kept = invite.to_h.slice(:email, :first_name, :key, :last_name, :resource_instance_id, :role_id,
                           :status, :tenant_id)
  invite = permit.user_invites.update(invite.id, **kept, first_name: 'Carol')
  puts "Invited #{invite.first_name}"

  user = permit.user_invites.approve(invite.id, email: invite.email, key: key)
  puts "#{user.key} is a user now"

  # An approval uses the user with this key if there is one. Such a user is older than the invite.
  permit.users.delete(key) if user.created_at > invite.created_at
ensure
  permit.user_invites.delete(invite.id)
  permit.close
end
