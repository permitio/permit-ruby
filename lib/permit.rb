# frozen_string_literal: true

require 'json'
require 'logger'
require 'net/http'
require 'permit/config'
require 'permit/api/api'

# Check access against a Policy Decision Point and manage Permit users.
class Permit
  attr_accessor :config, :logger, :api, :elements, :enforcement

  DEFAULT_API_URL = PermitConfig::DEFAULT_API_URL
  DEFAULT_PDP_URL = PermitConfig::DEFAULT_PDP_URL
  DEFAULT_TENANT = 'default'

  def initialize(token, pdp_url = DEFAULT_PDP_URL, api_url = DEFAULT_API_URL,
                 debug = false, logger = Logger.new($stdout))
    @config = PermitConfig.new(token, api_url, pdp_url, debug: debug, logger: logger)
    @logger = logger
    @api = PermitApiClient.new(@config, logger)
    @elements = @api.elements
  end

  # Ask the PDP for a decision. Only an explicit JSON true grants access.
  def check(user, action, resource, context = {})
    input = {
      user: user.is_a?(String) ? { key: user } : user,
      action: action,
      resource: resource.is_a?(String) ? parse_resource(resource) : resource,
      context: context
    }
    decision = JSON.parse(request_decision(input))
    decision.is_a?(Hash) && decision['allow'] == true
  end

  # Create a missing user or update an existing user's supplied attributes.
  def sync_user(user)
    api.users.sync_user(user)
  end

  private

  def parse_resource(resource)
    type, key = resource.split(':', 2)
    { type: type, key: key || type, tenant: DEFAULT_TENANT }
  end

  def request_decision(input)
    uri = URI("#{config.pdp_url.delete_suffix('/')}/allowed")
    request = decision_request(uri, input)
    response = Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == 'https') do |http|
      http.request(request)
    end
    raise "Permit PDP returned HTTP #{response.code} for /allowed" unless response.code == '200'

    response.body
  end

  def decision_request(uri, input)
    request = Net::HTTP::Post.new(uri, 'Content-Type' => 'application/json')
    request['Authorization'] = "Bearer #{config.token}"
    request.body = JSON.generate(input)
    request
  end
end
