# frozen_string_literal: true

# Says that a document can be the parent of a comment. It needs PERMIT_API_KEY, and an environment
# with the resources `document` and `comment`. Take a key that no relation of the resource has: the
# example deletes the relation again.
#
#     ruby examples/resource_relations.rb parent

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'parent')

# The relation belongs to the comment, which is its object, and names the document as its subject.
permit.resource_relations.create('comment', key: key, name: 'Parent', subject_resource: 'document')

permit.resource_relations.all('comment').each do |relation|
  puts "A #{relation.subject_resource} can be the #{relation.key} of a #{relation.object_resource}"
end

# This also deletes the relationship tuples and the role derivations that use the relation.
permit.resource_relations.delete('comment', key)
permit.close
