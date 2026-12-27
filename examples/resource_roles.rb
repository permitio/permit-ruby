# frozen_string_literal: true

# Creates a role on single documents, and gives it to the owner of the folder too. It needs
# PERMIT_API_KEY, and an environment with the resource `document` and its action `read`, the
# resource `folder` with the role `owner`, and the relation `parent` from a document to its folder.
# Take a key that no role of the resource has: the example deletes the role again.
#
#     ruby examples/resource_roles.rb reviewer

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'reviewer')

# A permission of a resource role is only the action, and not `document:read`.
created = permit.resource_roles.create('document', key: key, name: 'Reviewer',
                                                   permissions: ['read'])
puts "#{created.name} can #{created.permissions.to_a.join(' and ')} a document"

# From now on, the owner of a folder is a reviewer of each document in it.
rule = { role: 'owner', on_resource: 'folder', linked_by_relation: 'parent' }
derived = permit.resource_roles.create_role_derivation('document', key, rule)
puts "The #{derived.role} of a #{derived.on_resource} is a #{key} of its documents"

# This also deletes the derivation.
permit.resource_roles.delete('document', key)
permit.close
