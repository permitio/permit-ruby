# frozen_string_literal: true

# Asks for a role as one user, and approves it as another. It needs PERMIT_API_KEY, and an
# environment with both users in the tenant `default`. The Elements configuration `document-access`
# is an approval flow in which a role of the reviewer has level 1, and the role `editor` level 3.
# These methods are early access.
#
#     ruby examples/access_requests.rb alice dana

require 'permit-sdk'

permit = Permit::Client.new
user = ARGV.fetch(0, 'alice')
reviewer = ARGV.fetch(1, 'dana')
place = { config: 'document-access', tenant: 'default' }

asked = permit.access_requests.create(**place, user: user, reason: 'I write the next report',
                                               details: { tenant: 'default', role: 'editor' })
puts "The request of #{user} is #{asked.status}"

begin
  reviewed = permit.access_requests.approve(asked.id, **place, user: reviewer,
                                                               reviewer_comment: 'Welcome')
  puts "Now it is #{reviewed.status}"

  # Takes the role away again. The request stays in the list, because nothing deletes one.
  permit.users.unassign_role(user, role: 'editor', tenant: 'default')
rescue Permit::ForbiddenError
  puts "#{reviewer} may not review it, or somebody was faster"
end

permit.close
