# frozen_string_literal: true

# Creates an API key that can only read one environment, uses it, gives it a new secret, and deletes
# it. It needs a PERMIT_API_KEY with admin access to the environment. The arguments are the keys of
# the project and the environment.
#
#     ruby examples/api_keys.rb shop dev

require 'permit-sdk'

permit = Permit::Client.new
target = permit.environments.get(ARGV.fetch(0, 'shop'), ARGV.fetch(1, 'dev'))

key = permit.api_keys.create(
  name: 'Example', access_level: Permit::Models::MemberAccessLevel::READ,
  organization_id: target.organization_id, project_id: target.project_id, environment_id: target.id
)
begin
  # A secret does not print. Keep what reveal returns out of your logs.
  puts "#{key.name} has the secret #{key.secret}"

  reader = Permit::Client.new(api_key: key.secret.reveal)
  puts "It reads #{reader.roles.all.count} roles in #{target.key}"
  reader.close

  # The old secret stops working, so give the new one to each client and PDP that uses the key.
  rotated = permit.api_keys.rotate_secret(key.id)
  puts "It has a new secret: #{rotated.secret != key.secret}"
ensure
  permit.api_keys.delete(key.id)
  permit.close
end
