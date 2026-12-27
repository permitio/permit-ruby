# frozen_string_literal: true

# Puts two documents into a folder, and lists what the folder holds. It needs PERMIT_API_KEY, and an
# environment with the tenant `default` and the resources `document` and `folder`, where `document`
# has the relation `parent` to `folder`. At the end, it deletes the folder and the documents.
#
#     ruby examples/relationship_tuples.rb

require 'permit-sdk'

permit = Permit::Client.new
folder = 'folder:example-reports'
documents = %w[document:example-march document:example-april]

# The folder is the parent of each document. What does not exist yet is created in the tenant.
permit.relationship_tuples.bulk_create(
  documents.map do |document|
    { subject: folder, relation: 'parent', object_key: document, tenant: 'default' }
  end
)

permit.relationship_tuples.all(subject: folder, relation: 'parent').each do |tuple|
  puts "#{tuple.object_key} is in #{tuple.subject}"
end

# Takes one document out of the folder. The document itself stays.
permit.relationship_tuples.delete(subject: folder, relation: 'parent', object_key: documents.first)

# Deletes the folder and the documents with their tuples.
permit.resource_instances.bulk_delete([folder, *documents])
permit.close
