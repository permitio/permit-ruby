# frozen_string_literal: true

# Lets the Permit proxy call a service with its token, for users who may read a document. It needs
# REPORTS_TOKEN, the token of the service, and a PERMIT_API_KEY that may change the environment.
# The example deletes its proxy config at the end. If the environment has no resource `document`
# with the action `read`, the API creates it, and it stays.
#
#     ruby examples/proxy_configs.rb

require 'permit-sdk'

permit = Permit::Client.new
url = 'https://reports.example.com/documents'
read = { http_method: 'get', url: url, resource: 'document', action: 'read' }

# The secret also says how the proxy sends it, here as a bearer token.
token = Permit::ProxyConfigSecret.bearer(ENV.fetch('REPORTS_TOKEN'))
config = permit.proxy_configs.create(key: 'reports-example', name: 'Reports', secret: token,
                                     mapping_rules: [read])
puts "#{config.name} uses #{config.auth_mechanism}, and its secret prints as #{config.secret}"

# A rule for another method is added, and the first one stays.
config = permit.proxy_configs.update('reports-example',
                                     mapping_rules: [read.merge(http_method: 'head')])
config.mapping_rules.each do |rule|
  puts "#{rule.http_method} #{rule.url} needs #{rule.action} on #{rule.resource}"
end

permit.proxy_configs.delete('reports-example')
permit.close
