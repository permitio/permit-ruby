# frozen_string_literal: true

# Logs a user in to Permit Elements, as the login route of an application does. It needs
# PERMIT_API_KEY, and an environment with the user in the tenant `default`. An application takes the
# user and the tenant from the session that it authenticated.
#
#     ruby examples/elements.rb alice

require 'permit-sdk'
require 'uri'

permit = Permit::Client.new
user = ARGV.fetch(0, 'alice')

login = permit.elements.login_as(user: user, tenant: 'default')

# A login that the API refuses raises no error.
if login.error
  puts "#{user} is not logged in: #{login.error}"
else
  # The URL logs the user in, so send it only to the browser of this user. In a text it is
  # [REDACTED], and reveal gives it.
  puts "Redirect #{user} to #{URI(login.redirect_url.reveal).host}"
end

permit.close
