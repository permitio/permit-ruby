# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The configurations of Permit Elements.
    class ElementsConfigs < Internal::Service
      # Creates a configuration.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [Models::ElementsConfigCreate, Hash] the new configuration
      # @param fields the same as keywords, in place of `config`
      # @return [Models::ElementsConfigRead] the configuration that was created. Its
      #   `roles_to_levels` leaves out the roles of the new configuration.
      #   {Permit::Services::ElementsConfigs#get} returns them.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the key is taken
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

      # Returns a configuration.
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

      # Returns one page of the configurations.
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

      # Reads all pages of {Permit::Services::ElementsConfigs#list}, each one when a loop gets
      # there.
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
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the configuration
      # @param update [Models::ElementsConfigUpdate, Hash] what to change
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ElementsConfigRead] the configuration after the change. Its
      #   `roles_to_levels` leaves out the roles that had no level before.
      #   {Permit::Services::ElementsConfigs#get} returns them.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such configuration
      # @raise [Error] if the call fails
      def update(config, update = UNSET, **fields)
        save(Routes::ELEMENTS_CONFIGS_UPDATE,
             body(Models::ElementsConfigUpdate, update, fields, 'update'),
             keys: { elements_config_id: config })
      end

      private

      # Every text of a webhook can hold a credential, also its URL.
      def save(route, body, **parts)
        one(route, Models::ElementsConfigRead,
            body: body, secrets: (body['webhook'] || {}).values.grep(String), **parts)
      end
    end
  end
end
