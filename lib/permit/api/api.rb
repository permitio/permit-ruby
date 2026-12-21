# frozen_string_literal: true

require 'openapi_client'
require 'permit/api/users'
require 'permit/api/resources'
require 'permit/api/tenants'
require 'permit/api/elements'

# Keep the transport and its credentials local to a single Permit client.
class PermitApiClient
  attr_accessor :config, :logger, :client, :tenants, :resources, :roles, :users, :elements

  def initialize(config, logger)
    @config = config
    @logger = logger
    @client = build_client
    @users = UsersApi.new(OpenapiClient::UsersApi.new(client), config, logger)
    @tenants = TenantsApi.new(OpenapiClient::TenantsApi.new(client), config, logger)
    @resources = ResourcesApi.new(OpenapiClient::ResourcesApi.new(client), config, logger)
    @elements = ElementsApi.new(OpenapiClient::AuthenticationApi.new(client), config, logger)
  end

  private

  def build_client
    uri = api_uri
    settings = OpenapiClient::Configuration.new
    settings.scheme = uri.scheme
    settings.host = uri.authority
    settings.base_path = uri.path
    settings.access_token = config.token
    settings.server_index = nil
    OpenapiClient::ApiClient.new(settings)
  end

  def api_uri
    uri = URI(config.api_url)
    return uri if uri.is_a?(URI::HTTP) && uri.host

    raise ArgumentError, 'Expected an HTTP(S) API URL with a host'
  end
end
