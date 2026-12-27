# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The API keys of the organization. The scope of the client does not matter here.
    #
    # To read, create, delete or rotate a key, the client needs an API key with admin access to the
    # organization, project or environment that the key is for. {#list} and {#get_environment_key}
    # say what they need.
    #
    # The secret of a key is a {Secret}, which does not print. {Secret#reveal} gives the text.
    class ApiKeys < Internal::Service
      # Creates an API key. Without `object_type`, the key is for one environment, and needs the ID
      # of the project and of the environment. Without `access_level`, it has admin access.
      #
      #     staging = permit.environments.get('shop', 'staging')
      #     permit.api_keys.create(organization_id: staging.organization_id,
      #                            project_id: staging.project_id, environment_id: staging.id,
      #                            access_level: 'read', name: 'Reports')
      #
      # @param api_key [Models::ApiKeyCreate, Hash] the key to create
      # @param fields the same as keywords, in place of `api_key`
      # @return [Models::ApiKeyRead] the new key with its secret
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def create(api_key = UNSET, **fields)
        one(Routes::API_KEYS_CREATE, Models::ApiKeyRead,
            body: body(Models::ApiKeyCreate, api_key, fields, 'api_key'))
      end

      # Deletes an API key. Every client and PDP that uses the key loses access. The API refuses to
      # delete the key of an environment that {#get_environment_key} returns.
      #
      # @param api_key_id [String] the ID that {#list} and {#create} return with the key
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the API does not allow deleting the key
      # @raise [NotFoundError] if there is no such key, unless an earlier attempt of this call may
      #   have deleted it
      # @raise [Error] if the call fails
      def delete(api_key_id) = none(Routes::API_KEYS_DELETE, keys: { api_key_id: api_key_id })

      # Reads an API key with its secret.
      #
      # @param api_key_id [String] the ID that {#list} and {#create} return with the key
      # @return [Models::ApiKeyRead] the key
      # @raise [ArgumentError] if an argument is not valid, or is `scope`, because the API reads
      #   that path as {Checks#get_scope}. Nothing is sent then.
      # @raise [NotFoundError] if there is no such key
      # @raise [Error] if the call fails
      def get(api_key_id)
        if Types.text(api_key_id, 'api_key_id') == 'scope'
          raise ArgumentError, "api_key_id is 'scope', and the API reads that path as " \
                               'Permit::Client#get_scope. Use the ID of a key.'
        end

        one(Routes::API_KEYS_GET, Models::ApiKeyRead, keys: { api_key_id: api_key_id })
      end

      # Reads the API key of an environment with its secret. A PDP of the environment uses this key.
      # The client needs an API key with write or admin access to the environment.
      #
      #     secret = permit.api_keys.get_environment_key('shop', 'staging').secret
      #     staging = Permit::Client.new(api_key: secret.reveal)
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment
      # @return [Models::ApiKeyRead] the key
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such project or environment
      # @raise [Error] if the call fails
      def get_environment_key(project, environment)
        one(Routes::API_KEYS_GET_ENVIRONMENT_KEY, Models::ApiKeyRead,
            keys: { proj_id: project, env_id: environment })
      end

      # Reads one page of the API keys, without their secrets. {#get} returns the secret of a key.
      # This needs an API key of the organization with admin access.
      #
      # @param object_type [String] only keys of this level, one of {Models::ApiKeyObjectType}, such
      #   as `env` for keys that act on one environment
      # @param project [String] only keys that act on this project or on an environment of it, by
      #   the ID of the project. The API does not find a project by its key here.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ApiKeyRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(object_type: UNSET, project: UNSET, page: 1, per_page: nil)
        page(Routes::API_KEYS_LIST, Models::ApiKeyRead, page, per_page,
             filters: { object_type:, project: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.api_keys.all(object_type: 'org').each { |key| puts "#{key.id} #{key.name}" }
      #
      # @param object_type [String] only keys of this level, one of {Models::ApiKeyObjectType}, such
      #   as `env` for keys that act on one environment
      # @param project [String] only keys that act on this project or on an environment of it, by
      #   the ID of the project. The API does not find a project by its key here.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ApiKeyRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(object_type: UNSET, project: UNSET, page: 1, per_page: nil)
        pages(Routes::API_KEYS_LIST, Models::ApiKeyRead, page, per_page,
              filters: { object_type:, project: })
      end

      # Gives an API key a new secret, and revokes the old one. A client that uses the key has to be
      # created again with the new secret.
      #
      # The request is sent once, whatever the `max_retries` of the client is, because each rotation
      # revokes the secret of the one before. After a {ConnectionError} or a {ServerError}, the key
      # can have a new secret, which {#get} returns. If this client uses the key itself, its old
      # secret may no longer work, so read the new one with another API key.
      #
      # @param api_key_id [String] the ID that {#list} and {#create} return with the key
      # @return [Models::ApiKeyRead] the key with its new secret
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such key
      # @raise [Error] if the call fails
      def rotate_secret(api_key_id)
        one(Routes::API_KEYS_ROTATE_SECRET, Models::ApiKeyRead, keys: { api_key_id: api_key_id })
      end
    end
  end
end
