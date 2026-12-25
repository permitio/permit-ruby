# frozen_string_literal: true

# Creates a tenant for a new customer, adds its first user, and deletes both again. It needs
# PERMIT_API_KEY. The arguments are the keys of the new tenant and of the new user.
#
#     ruby examples/tenants.rb example-acme example-carol

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'example-acme')
carol = ARGV.fetch(1, 'example-carol')

# If there is a tenant with this key, the call raises a Permit::ConflictError and changes nothing.
permit.tenants.create(key: key, name: 'Acme Inc', attributes: { tier: 'gold' })
begin
  # This creates the user. To add one that exists, use users.assign_role with the tenant.
  permit.tenants.add_user(key, key: carol, email: 'carol@example.com')
  permit.tenants.all_tenant_users(key).each { |user| puts "#{user.key} belongs to #{key}" }

  # Only what the update names changes. New attributes replace all old ones.
  changed = permit.tenants.update(key, attributes: { tier: 'platinum' })
  puts "#{changed.name} has the tier #{changed.attributes['tier']}"

  # The user belongs to no other tenant, so this also deletes the user.
  permit.tenants.remove_user(key, carol)
ensure
  permit.tenants.delete(key)
  permit.close
end
