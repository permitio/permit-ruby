# frozen_string_literal: true

# Creates a project with one environment, changes it, and deletes it again. It needs a
# PERMIT_API_KEY of an organization, with write or admin access. If there is already a project with
# the key, the example fails and changes nothing.
#
#     ruby examples/projects.rb example-shop

require 'permit-sdk'

permit = Permit::Client.new
key = ARGV.fetch(0, 'example-shop')

# Without initial_environments, a project gets the environments Development and Production.
project = permit.projects.create(key: key, name: 'Shop',
                                 initial_environments: [{ key: 'dev', name: 'Development' }])
begin
  environments = permit.environments.all(project.key).map(&:key)
  puts "#{project.key} has #{environments.join(', ')}"

  # Only what the update names changes. nil removes a description.
  changed = permit.projects.update(project.key, description: 'Orders and payments')
  puts "#{changed.name}: #{changed.description}"

  puts "The API key reads #{permit.projects.all.count} projects"
ensure
  # This also deletes the environments of the project, with all their data.
  permit.projects.delete(project.key)
  permit.close
end
