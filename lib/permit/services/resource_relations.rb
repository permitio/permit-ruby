# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The relations of a resource to other resources, such as a folder that is the parent of a
    # document. A relation is defined on its object, which is the document in this example, and
    # names its subject. The `resource` of a method is always the object. To connect two single
    # objects, use {RelationshipTuples#create}.
    class ResourceRelations < Internal::Service
      # Creates a relation. Here, a folder can be the parent of a document:
      #
      #     permit.resource_relations.create('document', key: 'parent', name: 'Parent',
      #                                                  subject_resource: 'folder')
      #
      # @param resource [String] the key or ID of the resource
      # @param relation [Models::RelationCreate, Hash] the relation to create
      # @param fields the same as keywords, in place of `relation`
      # @return [Models::RelationRead] the relation as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has a relation with this key
      # @raise [NotFoundError] if there is no such resource or subject resource
      # @raise [Error] if the call fails
      def create(resource, relation = UNSET, **fields)
        one(Routes::RESOURCE_RELATIONS_CREATE, Models::RelationRead,
            keys: { resource_id: resource },
            body: body(Models::RelationCreate, relation, fields, 'relation'))
      end

      # Deletes a relation, with the relationship tuples and the role derivations that use it. Users
      # lose the access that they had through them.
      #
      # @param resource [String] the key or ID of the resource
      # @param relation [String] the key or ID of the relation
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or relation, unless an earlier attempt
      #   of this call may have deleted it
      # @raise [Error] if the call fails
      def delete(resource, relation)
        none(Routes::RESOURCE_RELATIONS_DELETE,
             keys: { resource_id: resource, relation_id: relation })
      end

      # Reads a relation.
      #
      # @param resource [String] the key or ID of the resource
      # @param relation [String] the key or ID of the relation
      # @return [Models::RelationRead] the relation
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or relation
      # @raise [Error] if the call fails
      def get(resource, relation)
        one(Routes::RESOURCE_RELATIONS_GET, Models::RelationRead,
            keys: { resource_id: resource, relation_id: relation })
      end

      # Reads one page of the relations of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::RelationRead>] the page, which is empty if there is no such resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource, page: 1, per_page: nil)
        page(Routes::RESOURCE_RELATIONS_LIST, Models::RelationRead, page, per_page,
             keys: { resource_id: resource })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.resource_relations.all('document').each { |relation| puts relation.key }
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::RelationRead>] the items of all pages, or none if there is no such
      #   resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource, page: 1, per_page: nil)
        pages(Routes::RESOURCE_RELATIONS_LIST, Models::RelationRead, page, per_page,
              keys: { resource_id: resource })
      end
    end
  end
end
