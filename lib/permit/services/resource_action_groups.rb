# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The action groups of a resource. A group names several actions of the resource, so that one
    # permission can stand for all of them.
    class ResourceActionGroups < Internal::Service
      # Creates an action group.
      #
      #     permit.resource_action_groups.create('document', key: 'manage', name: 'Manage',
      #                                          actions: %w[read write])
      #
      # @param resource [String] the key or ID of the resource
      # @param action_group [Models::ResourceActionGroupCreate, Hash] the action group to create
      # @param fields the same as keywords, in place of `action_group`
      # @return [Models::ResourceActionGroupRead] the action group as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has an action group or an action with this
      #   key
      # @raise [NotFoundError] if there is no such resource, or it does not have an action that the
      #   group names
      # @raise [Error] if the call fails
      def create(resource, action_group = UNSET, **fields)
        one(Routes::RESOURCE_ACTION_GROUPS_CREATE, Models::ResourceActionGroupRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceActionGroupCreate, action_group, fields, 'action_group'))
      end

      # Deletes an action group, with the permissions that name it.
      #
      # @param resource [String] the key or ID of the resource
      # @param action_group [String] the key or ID of the action group
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or action group, unless an earlier
      #   attempt of this call may have deleted it
      # @raise [Error] if the call fails
      def delete(resource, action_group)
        none(Routes::RESOURCE_ACTION_GROUPS_DELETE,
             keys: { resource_id: resource, action_group_id: action_group })
      end

      # Reads an action group.
      #
      # @param resource [String] the key or ID of the resource
      # @param action_group [String] the key or ID of the action group
      # @return [Models::ResourceActionGroupRead] the action group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or action group
      # @raise [Error] if the call fails
      def get(resource, action_group)
        one(Routes::RESOURCE_ACTION_GROUPS_GET, Models::ResourceActionGroupRead,
            keys: { resource_id: resource, action_group_id: action_group })
      end

      # Reads one page of the action groups of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param attributes [Hash] only action groups that have all of these attributes with these
      #   values, such as `{ risk: 'high' }`. A value is a text, a number, true or false. The API
      #   compares the text of the values, with the same case. So `true` also finds the text
      #   `"true"`, and `10` does not find a value that was saved as `10.0`.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceActionGroupRead>] the page, which is empty if there is no such
      #   resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource, attributes: UNSET, page: 1, per_page: nil)
        page(Routes::RESOURCE_ACTION_GROUPS_LIST, Models::ResourceActionGroupRead, page, per_page,
             keys: { resource_id: resource }, attributes: attributes)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param resource [String] the key or ID of the resource
      # @param attributes [Hash] only action groups that have all of these attributes with these
      #   values, such as `{ risk: 'high' }`. A value is a text, a number, true or false. The API
      #   compares the text of the values, with the same case. So `true` also finds the text
      #   `"true"`, and `10` does not find a value that was saved as `10.0`.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceActionGroupRead>] the items of all pages, none if there is no
      #   such resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource, attributes: UNSET, page: 1, per_page: nil)
        pages(Routes::RESOURCE_ACTION_GROUPS_LIST, Models::ResourceActionGroupRead, page, per_page,
              keys: { resource_id: resource }, attributes: attributes)
      end

      # Changes an action group. Fields that the update leaves out stay as they are, and each field
      # that it has replaces the whole old value. So a new list of actions must name all that the
      # group is to keep.
      #
      # @param resource [String] the key or ID of the resource
      # @param action_group [String] the key or ID of the action group
      # @param update [Models::ResourceActionGroupUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceActionGroupRead] the action group after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource, action group or action
      # @raise [Error] if the call fails
      def update(resource, action_group, update = UNSET, **fields)
        one(Routes::RESOURCE_ACTION_GROUPS_UPDATE, Models::ResourceActionGroupRead,
            keys: { resource_id: resource, action_group_id: action_group },
            body: body(Models::ResourceActionGroupUpdate, update, fields, 'update'))
      end
    end
  end
end
