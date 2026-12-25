# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The configurations of Permit Elements. A configuration has the type and the settings of an
    # embedded user interface, and the level that each role has in it. {Elements} and
    # {AccessRequests} take the key or the ID of one.
    class ElementsConfigs < Internal::Service
      # A credential with its scheme, and the credential alone.
      WITH_SCHEME = /\A\s*(?:bearer|basic|token)\s+(\S.*)/mi
      private_constant :WITH_SCHEME

      # Creates a configuration.
      #
      #     permit.elements_configs.create(key: 'members', name: 'Members',
      #                                    elements_type: 'user_management', settings: {},
      #                                    roles_to_levels: { 'LEVEL_1' => ['admin'] })
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [Models::ElementsConfigCreate, Hash] the configuration to create
      # @param fields the same as keywords, in place of `config`
      # @return [Models::ElementsConfigRead] the configuration as the API stored it. Its
      #   `roles_to_levels` leaves out the roles of the new configuration. {#get} returns them.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a configuration with this key
      # @raise [Error] if the call fails
      def create(config = UNSET, **fields)
        save(Routes::ELEMENTS_CONFIGS_CREATE,
             body(Models::ElementsConfigCreate, config, fields, 'config'))
      end

      # Deletes a configuration.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the configuration
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such configuration, unless an earlier attempt of this
      #   call may have deleted it
      # @raise [Error] if the call fails
      def delete(config)
        none(Routes::ELEMENTS_CONFIGS_DELETE, keys: { elements_config_id: config })
      end

      # Reads a configuration.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the configuration
      # @return [Models::ElementsConfigRead] the configuration
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such configuration
      # @raise [Error] if the call fails
      def get(config)
        one(Routes::ELEMENTS_CONFIGS_GET, Models::ElementsConfigRead,
            keys: { elements_config_id: config })
      end

      # Reads one page of the configurations.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ElementsConfigRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(page: 1, per_page: nil)
        page(Routes::ELEMENTS_CONFIGS_LIST, Models::ElementsConfigRead, page, per_page)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ElementsConfigRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(page: 1, per_page: nil)
        pages(Routes::ELEMENTS_CONFIGS_LIST, Models::ElementsConfigRead, page, per_page)
      end

      # Changes a configuration. A webhook in the update replaces both the URL and the bearer token
      # of the old one, so a webhook without a token removes the token.
      #
      # A role that `roles_to_levels` leaves out keeps its level. To take the level of a role away,
      # list the role under `HIDDEN`.
      #
      #     permit.elements_configs.update('members', roles_to_levels: { 'HIDDEN' => ['viewer'] })
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the configuration
      # @param update [Models::ElementsConfigUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ElementsConfigRead] the configuration after the change. Its
      #   `roles_to_levels` leaves out the roles that had no level before. {#get} returns them.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such configuration
      # @raise [Error] if the call fails
      def update(config, update = UNSET, **fields)
        save(Routes::ELEMENTS_CONFIGS_UPDATE,
             body(Models::ElementsConfigUpdate, update, fields, 'update'),
             keys: { elements_config_id: config })
      end

      private

      def save(route, body, **parts)
        one(route, Models::ElementsConfigRead,
            body: body, secrets: credentials(body['webhook'] || {}), **parts)
      end

      # What a reply could repeat. The URL of a webhook can hold a credential too.
      def credentials(webhook)
        webhook.values.flat_map { |text| [text, text[WITH_SCHEME, 1]&.rstrip].compact }
      end
    end
  end
end
