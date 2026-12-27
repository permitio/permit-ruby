# frozen_string_literal: true

# Copies the policy of an environment into a new one, and deletes the new one again. It needs a
# PERMIT_API_KEY of the project or its organization, with write or admin access. The arguments are
# the keys of the project, of the environment to copy, and of the new environment.
#
#     ruby examples/environments.rb shop dev example-copy

require 'permit-sdk'

permit = Permit::Client.new
project = ARGV.fetch(0, 'shop')
source = ARGV.fetch(1, 'dev')
target = { key: ARGV.fetch(2, 'example-copy'), name: 'Example copy' }

# A copy can take longer than the time limit of a call, so start it and ask for its result, for five
# minutes here. It fails if the new environment exists already.
copy = permit.environments.start_copy(project, source,
                                      target_environment: { new_environment: target }, wait: 10)
10.times do
  break unless copy.status == Permit::Models::TaskStatus::PROCESSING

  copy = permit.environments.get_copy_result(project, source, copy.task_id, wait: 30)
end
unless copy.status == Permit::Models::TaskStatus::SUCCESS
  abort "The copy has the status #{copy.status}. #{copy.error&.message}"
end

begin
  # Users, tenants and role assignments are not copied.
  stats = permit.environments.stats(project, target[:key]).stats
  puts "#{target[:key]} has #{stats.roles} roles and #{stats.resources} resources"
ensure
  permit.environments.delete(project, target[:key])
  permit.close
end
