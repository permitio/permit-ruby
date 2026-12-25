# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The attributes that instances of a resource can have, with the type of each one. Conditions of
    # a resource set can use them. The values are in {ResourceInstances}.
    class ResourceAttributes < Internal::Service
      # Creates an attribute. The resource keeps its other attributes.
      #
      #     permit.resource_attributes.create('document', key: 'pages', type: 'number')
      #
      # @param resource [String] the key or ID of the resource
      # @param attribute [Models::ResourceAttributeCreate, Hash] the attribute to create. Its type
      #   is one of {Models::AttributeType}.
      # @param fields the same as keywords, in place of `attribute`
      # @return [Models::ResourceAttributeRead] the attribute as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has an attribute with this key
      # @raise [NotFoundError] if there is no such resource
      # @raise [Error] if the call fails
      def create(resource, attribute = UNSET, **fields)
        one(Routes::RESOURCE_ATTRIBUTES_CREATE, Models::ResourceAttributeRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceAttributeCreate, attribute, fields, 'attribute'))
      end

      # Deletes an attribute. The API also deletes the resource sets of this resource whose
      # conditions use it, with the sets below them and the rules of all these sets, so users can
      # lose access. It keeps a set that uses the attribute only inside a `not`, and the sets of
      # other resources.
      #
      # @param resource [String] the key or ID of the resource
      # @param attribute [String] the key or ID of the attribute
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or attribute, unless an earlier attempt
      #   of this call may have deleted it
      # @raise [Error] if the call fails
      def delete(resource, attribute)
        none(Routes::RESOURCE_ATTRIBUTES_DELETE,
             keys: { resource_id: resource, attribute_id: attribute })
      end

      # Reads an attribute.
      #
      # @param resource [String] the key or ID of the resource
      # @param attribute [String] the key or ID of the attribute
      # @return [Models::ResourceAttributeRead] the attribute
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or attribute
      # @raise [Error] if the call fails
      def get(resource, attribute)
        one(Routes::RESOURCE_ATTRIBUTES_GET, Models::ResourceAttributeRead,
            keys: { resource_id: resource, attribute_id: attribute })
      end

      # Reads one page of the attributes of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceAttributeRead>] the page, which is empty if there is no such
      #   resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource, page: 1, per_page: nil)
        page(Routes::RESOURCE_ATTRIBUTES_LIST, Models::ResourceAttributeRead, page, per_page,
             keys: { resource_id: resource })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceAttributeRead>] the items of all pages, none if there is no
      #   such resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource, page: 1, per_page: nil)
        pages(Routes::RESOURCE_ATTRIBUTES_LIST, Models::ResourceAttributeRead, page, per_page,
              keys: { resource_id: resource })
      end

      # Changes an attribute. Fields that the update leaves out stay as they are, and each field
      # that it has replaces the whole old value.
      #
      # @param resource [String] the key or ID of the resource
      # @param attribute [String] the key or ID of the attribute
      # @param update [Models::ResourceAttributeUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceAttributeRead] the attribute after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or attribute
      # @raise [Error] if the call fails
      def update(resource, attribute, update = UNSET, **fields)
        one(Routes::RESOURCE_ATTRIBUTES_UPDATE, Models::ResourceAttributeRead,
            keys: { resource_id: resource, attribute_id: attribute },
            body: body(Models::ResourceAttributeUpdate, update, fields, 'update'))
      end
    end
  end
end
