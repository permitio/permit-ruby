# frozen_string_literal: true

# Defines an attribute of documents, and creates a document with a value for it. It needs
# PERMIT_API_KEY, and an environment with the resource `document` and the tenant `default`. Take a
# key that no attribute of the resource has: the example deletes the attribute and the document
# again.
#
#     ruby examples/resource_attributes.rb pages

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'pages')

attribute = permit.resource_attributes.create('document', key: key,
                                                          type: Permit::Models::AttributeType::NUMBER,
                                                          description: 'How long the document is')
puts "#{attribute.key} is a #{attribute.type}"

report = permit.resource_instances.create(resource: 'document', key: "report-with-#{key}",
                                          tenant: 'default', attributes: { key => 12 })
puts "#{report.key} has #{report.attributes[key]} #{key}"

permit.resource_attributes.all('document').each do |known|
  puts "#{known.key} (#{known.type}): #{known.description}"
end

permit.resource_instances.delete("document:#{report.key}")
permit.resource_attributes.delete('document', key)
permit.close
