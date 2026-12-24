# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The actions of a resource, such as `read`. A role or a condition set permits a user to perform
    # an action on a resource.
    class ResourceActions < Internal::Service
      # Creates an action.
      #
      # @param resource [String] the key or ID of the resource
      # @param action [Models::ResourceActionCreate, Hash] the action to create
      # @param fields the same as keywords, in place of `action`
      # @return [Models::ResourceActionRead] the action as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has an action or an action group with this
      #   key
      # @raise [NotFoundError] if there is no such resource
      # @raise [Error] if the call fails
      def create(resource, action = UNSET, **fields)
        one(Routes::RESOURCE_ACTIONS_CREATE, Models::ResourceActionRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceActionCreate, action, fields, 'action'))
      end

      # Deletes an action, with the permissions and the condition set rules that allow it. Action
      # groups lose it too.
      #
      # @param resource [String] the key or ID of the resource
      # @param action [String] the key or ID of the action
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or action, unless an earlier attempt of
      #   this call may have deleted it
      # @raise [Error] if the call fails
      def delete(resource, action)
        none(Routes::RESOURCE_ACTIONS_DELETE, keys: { resource_id: resource, action_id: action })
      end

      # Reads an action.
      #
      # @param resource [String] the key or ID of the resource
      # @param action [String] the key or ID of the action
      # @return [Models::ResourceActionRead] the action
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or action
      # @raise [Error] if the call fails
      def get(resource, action)
        one(Routes::RESOURCE_ACTIONS_GET, Models::ResourceActionRead,
            keys: { resource_id: resource, action_id: action })
      end

      # Reads one page of the actions of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only actions that have a
      #   value for an attribute, such as `attr_risk=high`. Send one parameter for each attribute;
      #   the list has the actions that match all of them. The API compares the text of the values,
      #   with the same case. So `true` also finds the text `"true"`, and `10` does not find a value
      #   that was saved as `10.0`.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceActionRead>] the page, which is empty if there is no such
      #   resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource, attributes: UNSET, page: 1, per_page: nil)
        page(Routes::RESOURCE_ACTIONS_LIST, Models::ResourceActionRead, page, per_page,
             keys: { resource_id: resource }, attributes: attributes)
      end

      # Reads all pages of {Permit::Services::ResourceActions#list}, each one when a loop gets
      # there.
      #
      # @param resource [String] the key or ID of the resource
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only actions that have a
      #   value for an attribute, such as `attr_risk=high`. Send one parameter for each attribute;
      #   the list has the actions that match all of them. The API compares the text of the values,
      #   with the same case. So `true` also finds the text `"true"`, and `10` does not find a value
      #   that was saved as `10.0`.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceActionRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource, attributes: UNSET, page: 1, per_page: nil)
        pages(Routes::RESOURCE_ACTIONS_LIST, Models::ResourceActionRead, page, per_page,
              keys: { resource_id: resource }, attributes: attributes)
      end

      # Changes an action. Fields that the update leaves out stay as they are, and each field that
      # it has replaces the whole old value.
      #
      # @param resource [String] the key or ID of the resource
      # @param action [String] the key or ID of the action
      # @param update [Models::ResourceActionUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceActionRead] the action after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or action
      # @raise [Error] if the call fails
      def update(resource, action, update = UNSET, **fields)
        one(Routes::RESOURCE_ACTIONS_UPDATE, Models::ResourceActionRead,
            keys: { resource_id: resource, action_id: action },
            body: body(Models::ResourceActionUpdate, update, fields, 'update'))
      end
    end
  end
end
