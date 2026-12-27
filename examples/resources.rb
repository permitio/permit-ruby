# frozen_string_literal: true

# Creates a type of object to protect, with the actions that users can do on it, and changes it. It
# needs PERMIT_API_KEY. Take a key that no resource has: the example deletes the resource again.
#
#     ruby examples/resources.rb invoice

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'invoice')

# Each action has a definition, which can be empty.
created = permit.resources.create(
  key: key, name: 'Invoice', type_attributes: { owner: 'billing' },
  actions: { read: {}, pay: { name: 'Pay the invoice' } }
)
puts "Users can #{created.actions.keys.sort.join(' and ')} an #{created.name}"

permit.resources.all(attributes: { owner: 'billing' }).each do |resource|
  puts "#{resource.key} belongs to billing"
end

# An update changes only what it names.
changed = permit.resources.update(key, description: 'What a customer has to pay')
puts "#{changed.name}: #{changed.description}"

# A replacement has to name every action that the resource keeps. This one removes `pay`.
replaced = permit.resources.replace(key, name: 'Invoice', actions: { read: {} })
puts "Users can #{replaced.actions.keys.join(' and ')} an #{replaced.name}"

permit.resources.delete(key)
permit.close
