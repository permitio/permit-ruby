# frozen_string_literal: true

# Asks the PDP in the terms of AuthZEN. It needs PERMIT_API_KEY, and PERMIT_PDP_URL if the PDP is
# not at http://localhost:7766. The answers depend on the policy of the environment.
#
#     ruby examples/auth_zen.rb alice

require 'permit-sdk'

permit = Permit::Client.new
subject = { type: 'user', id: ARGV.fetch(0, 'alice') }
# Always name the tenant: these questions do not use the default tenant of the client.
report = { type: 'document', id: 'report-7', tenant: 'default' }

# A decision is an object, and in Ruby an object is always true. So ask allowed?.
decision = permit.auth_zen.evaluation(subject: subject, action: 'read', resource: report)
puts "Read: #{decision.allowed? ? 'allowed' : 'denied'}"

actions = %w[read write]
questions = actions.map { |action| { subject: subject, action: action, resource: report } }
decisions = permit.auth_zen.evaluations(questions)
actions.zip(decisions) { |action, answer| puts "#{action}: #{answer.allowed?}" }
puts 'The user may do both.' if decisions.all?(&:allowed?)

permit.close
