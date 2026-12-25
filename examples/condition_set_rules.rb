# frozen_string_literal: true

# Lets the users of one set read the documents of another, and takes the permission away again if it
# is new. It needs PERMIT_API_KEY, and an environment with the resource `document`, which has the
# action `read`. The arguments are the keys of a user set and of a resource set of `document`. See
# examples/condition_sets.rb for how to create them.
#
#     ruby examples/condition_set_rules.rb employees public_documents

require 'permit-sdk'

permit = Permit::Client.new
rule = { user_set: ARGV.fetch(0, 'employees'), permission: 'document:read',
         resource_set: ARGV.fetch(1, 'public_documents') }

created = begin
  permit.condition_set_rules.create(rule)
rescue Permit::ConflictError
  puts 'There is already such a rule'
  []
end

# The filter takes the key of the action alone, and not document:read.
permit.condition_set_rules.all(user_set: rule[:user_set], permission: 'read').each do |found|
  puts "#{found.user_set} has #{found.permission} on #{found.resource_set}"
end

permit.condition_set_rules.delete(rule) if created.any?
permit.close
