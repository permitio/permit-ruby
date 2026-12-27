# frozen_string_literal: true

# Defines an attribute of users, and creates a user with a value for it. It needs PERMIT_API_KEY.
# Take a key that no attribute of users has: the example deletes the attribute and the user again.
#
#     ruby examples/user_attributes.rb department

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'department')

attribute = permit.user_attributes.create(key: key, type: Permit::Models::AttributeType::STRING)
puts "#{attribute.key} is a #{attribute.type}"

user = permit.users.create(key: "user-with-#{key}", attributes: { key => 'sales' })
puts "#{user.key} has the #{key} #{user.attributes[key]}"

permit.user_attributes.all.each { |known| puts "Users can have a #{known.key} (#{known.type})" }

permit.users.delete(user.key)
permit.user_attributes.delete(key)
permit.close
