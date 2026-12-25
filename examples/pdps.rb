# frozen_string_literal: true

# Lists the PDPs of the environment, and tells them to read all their data again. It needs a
# PERMIT_API_KEY that may write to the environment. The stored data stays as it is.
#
#     ruby examples/pdps.rb

require 'permit-sdk'

permit = Permit::Client.new

pdps = permit.pdps.all.to_a
pdps.each { |pdp| puts "Found the PDP #{pdp.name}" }

unless pdps.empty?
  # Returns at once. The PDPs read their data after that.
  refresh = permit.pdps.refresh(reason: 'The staff list changed')
  puts "Told #{refresh.pdp_ids.size} to refresh"

  # The same for one of them.
  refresh = permit.pdps.refresh_pdp(pdps.first.id, reason: 'The staff list changed')
  puts "The ID of this refresh is #{refresh.update_id}"
end

permit.close
