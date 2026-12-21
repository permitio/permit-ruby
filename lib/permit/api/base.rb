# frozen_string_literal: true

# Fetch the API-key scope once per Permit instance.
class PermitBaseApi
  attr_accessor :client, :config, :logger

  def initialize(client, config, logger)
    @logger = logger
    @config = config
    @client = client
  end

  def lazy_load_context
    config.context ||= OpenapiClient::APIKeysApi.new(client.api_client).get_api_key_scope
  end
end
