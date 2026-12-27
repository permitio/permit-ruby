# frozen_string_literal: true

# Saves one document of a tenant with an attribute, changes it, and deletes it. It needs
# PERMIT_API_KEY, and an environment with the resource `document` and the tenant `default`. Take a
# key that no document has: the example ends with an error if there is one.
#
#     ruby examples/resource_instances.rb report-8

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'report-8')

report = permit.resource_instances.create(key: key, resource: 'document', tenant: 'default',
                                          attributes: { confidential: true })
puts "#{report.key} is in #{report.tenant}"

# The other calls take the document with its resource.
name = "document:#{key}"
changed = permit.resource_instances.update(name, attributes: { confidential: false })
puts "#{name} is confidential: #{changed.attributes['confidential']}"

permit.resource_instances.all(resource: 'document', tenant: 'default').each do |instance|
  puts "document:#{instance.key} has #{instance.attributes}"
end

permit.resource_instances.delete(name)
begin
  permit.resource_instances.get(name)
rescue Permit::NotFoundError
  puts "#{name} is gone"
end
permit.close
