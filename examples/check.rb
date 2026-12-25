# frozen_string_literal: true

# Asks the PDP whether a user may read a document. It needs PERMIT_API_KEY, and PERMIT_PDP_URL if
# the PDP is not at http://localhost:7766. The answer depends on the policy of the environment.
#
#     ruby examples/check.rb alice

require 'permit-sdk'

# Without a decision there is no access. The program can tell the user to try again later.
def may_read?(permit, user, document)
  permit.check(user, 'read', document)
rescue Permit::Error => e
  warn "No access, because the check failed: #{e.message}"
  false
end

user = ARGV.fetch(0, 'alice')
permit = Permit::Client.new

# A whole type, and then one document in its tenant.
puts "#{user} may read documents: #{may_read?(permit, user, 'document')}"
report = { type: 'document', key: 'report-7', tenant: 'default' }
puts "#{user} may read report-7: #{may_read?(permit, user, report)}"

# Nothing listens at this address, so there is no decision.
unreachable = Permit::Client.new(pdp_url: 'http://127.0.0.1:1', max_retries: 0)
puts "Without a PDP: #{may_read?(unreachable, user, report)}"

[permit, unreachable].each(&:close)
