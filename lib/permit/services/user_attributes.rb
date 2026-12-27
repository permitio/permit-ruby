# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The attributes that users can have, with the type of each one. Conditions of a user set can
    # use them. The values are in {Users}.
    class UserAttributes < Internal::Service
      # Creates a user attribute.
      #
      #     permit.user_attributes.create(key: 'department', type: 'string')
      #
      # @param attribute [Models::ResourceAttributeCreate, Hash] the attribute to create. Its type
      #   is one of {Models::AttributeType}.
      # @param fields the same as keywords, in place of `attribute`
      # @return [Models::ResourceAttributeRead] the attribute as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if users already have an attribute with this key
      # @raise [Error] if the call fails
      def create(attribute = UNSET, **fields)
        one(Routes::USER_ATTRIBUTES_CREATE, Models::ResourceAttributeRead,
            body: body(Models::ResourceAttributeCreate, attribute, fields, 'attribute'))
      end

      # Deletes a user attribute. The API does not delete the user sets whose conditions use it, or
      # their rules. Change those first, because a policy reads a deleted attribute as undefined.
      #
      # @param attribute [String] the key or ID of the attribute
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such attribute, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(attribute)
        none(Routes::USER_ATTRIBUTES_DELETE, keys: { attribute_id: attribute })
      end

      # Reads a user attribute.
      #
      # @param attribute [String] the key or ID of the attribute
      # @return [Models::ResourceAttributeRead] the attribute
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such attribute
      # @raise [Error] if the call fails
      def get(attribute)
        one(Routes::USER_ATTRIBUTES_GET, Models::ResourceAttributeRead,
            keys: { attribute_id: attribute })
      end

      # Reads one page of the user attributes.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceAttributeRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(page: 1, per_page: nil)
        page(Routes::USER_ATTRIBUTES_LIST, Models::ResourceAttributeRead, page, per_page)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceAttributeRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(page: 1, per_page: nil)
        pages(Routes::USER_ATTRIBUTES_LIST, Models::ResourceAttributeRead, page, per_page)
      end

      # Changes a user attribute. Fields that the update leaves out stay as they are, and each field
      # that it has replaces the whole old value.
      #
      # @param attribute [String] the key or ID of the attribute
      # @param update [Models::ResourceAttributeUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceAttributeRead] the attribute after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such attribute
      # @raise [Error] if the call fails
      def update(attribute, update = UNSET, **fields)
        one(Routes::USER_ATTRIBUTES_UPDATE, Models::ResourceAttributeRead,
            keys: { attribute_id: attribute },
            body: body(Models::ResourceAttributeUpdate, update, fields, 'update'))
      end
    end
  end
end
