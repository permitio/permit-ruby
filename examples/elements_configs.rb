# frozen_string_literal: true

# Creates the configuration of an element in which admins manage users, changes it and deletes it.
# It needs PERMIT_API_KEY, and an environment with the roles `admin` and `viewer`. Take a key that
# is free: with one that is taken, the example stops and changes nothing. These methods are early
# access.
#
#     ruby examples/elements_configs.rb members

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'members')

permit.elements_configs.create(key: key, name: 'Members', settings: {},
                               elements_type: Permit::Models::ElementsType::USER_MANAGEMENT,
                               roles_to_levels: { 'LEVEL_1' => ['admin'] })

# Roles that the update leaves out keep their level.
changed = permit.elements_configs.update(key, name: 'People',
                                              roles_to_levels: { 'LEVEL_2' => ['viewer'] })
puts "#{changed.name} is a #{changed.elements_type}"

# The replies of a create and an update do not list new roles, so read the configuration.
permit.elements_configs.get(key).roles_to_levels.each do |level, roles|
  puts "#{level}: #{roles.map(&:key).join(', ')}"
end

permit.elements_configs.delete(key)
permit.close
