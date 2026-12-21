# frozen_string_literal: true

require 'uri'

# Settings and API-key scope owned by one SDK instance.
class PermitConfig
  DEFAULT_API_URL = 'https://api.permit.io'
  DEFAULT_PDP_URL = 'http://localhost:7766'

  attr_accessor :api_url, :token, :pdp_url, :context, :debug, :logger

  def initialize(token, api_url = DEFAULT_API_URL, pdp_url = DEFAULT_PDP_URL, context = nil,
                 debug: false, logger: nil)
    @api_url = api_url
    @pdp_url = pdp_url
    @context = context
    @token = token
    @debug = debug
    @logger = logger
  end

  # Avoid revealing the API key in console output and exception diagnostics.
  def inspect
    '#<PermitConfig token=[REDACTED]>'
  end
end
