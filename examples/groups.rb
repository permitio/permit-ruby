# frozen_string_literal: true

# Lets the members of a group read one document. It needs PERMIT_API_KEY, and an environment with
# the tenant `default`, the resource `document` with the role `viewer`, and the user. The example
# deletes the group and the document that it created. The resource type `group`, which the API
# creates with the first group, stays.
#
#     ruby examples/groups.rb alice

require 'permit-sdk'

permit = Permit::Client.new
user = ARGV.fetch(0, 'alice')

permit.resource_instances.create(key: 'handbook', resource: 'document', tenant: 'default')
permit.groups.create(group_instance_key: 'example-readers', group_tenant: 'default')

# Each member of the group gets the role. The tenant is always that of the group.
permit.groups.assign_role_to_group('example-readers', role: 'viewer', resource: 'document',
                                                      resource_instance: 'handbook',
                                                      tenant: 'default')
permit.groups.assign_user_to_group(user, 'example-readers', tenant: 'default')

permit.groups.all_users('example-readers').each { |member| puts "#{member.key} is a member" }
permit.groups.all_roles('example-readers').each do |held|
  puts "They are #{held.key} of #{held.resource.key}:#{held.resource_instance.key}"
end

# The members lose what they had through the group.
permit.groups.delete('example-readers')
permit.resource_instances.delete('document:handbook')
permit.close
