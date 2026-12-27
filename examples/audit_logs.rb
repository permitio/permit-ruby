# frozen_string_literal: true

# Shows what a user was denied in the last day, and which actions were denied most. It needs
# PERMIT_API_KEY, and an environment whose PDP has answered some checks. It changes nothing.
#
#     ruby examples/audit_logs.rb alice

require 'permit-sdk'

permit = Permit::Client.new
user = ARGV.fetch(0, 'alice')
yesterday = Time.now - (24 * 60 * 60)

# One page, with the newest first. The filter also finds users whose key, email or name has this
# text in it, so the program compares the key.
page = permit.audit_logs.list(users: user, decision: false, timestamp_from: yesterday)
denied = page.select { |log| log.user_key == user }
denied.each { |log| puts "#{log.timestamp}: no #{log.action} on #{log.resource_type}" }
puts "#{user} was denied nothing" if denied.empty?

# `all` asks for the next page when the loop gets there, and `first` ends the loop.
newest = permit.audit_logs.all(decision: false, timestamp_from: yesterday).first(500)
newest.map(&:action).tally.each { |action, count| puts "#{action} was denied #{count} times" }

permit.close
