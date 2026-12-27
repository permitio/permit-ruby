# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The resources of an environment. A resource is a type of object to protect, such as
    # `document`, with its actions, attributes, roles and relations. The single objects of a type
    # are in {ResourceInstances}.
    class Resources < Internal::Service
      # Creates a resource, with the actions, attributes, roles and relations that it names.
      #
      #     permit.resources.create(key: 'document', name: 'Document',
      #                             actions: { read: {}, share: { name: 'Share with others' } },
      #                             attributes: { pages: { type: 'number' } },
      #                             relations: { parent: 'folder' })
      #
      # @param resource [Models::ResourceCreate, Hash] the resource to create
      # @param fields the same as keywords, in place of `resource`
      # @return [Models::ResourceRead] the resource as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a resource or a tenant role with this key
      # @raise [NotFoundError] if the resource names another resource, a role or a permission that
      #   does not exist
      # @raise [Error] if the call fails
      def create(resource = UNSET, **fields)
        one(Routes::RESOURCES_CREATE, Models::ResourceRead,
            body: body(Models::ResourceCreate, resource, fields, 'resource'))
      end

      # Deletes a resource with everything that belongs to it: its actions, action groups,
      # attributes, relations, roles with their assignments, resource sets with their rules, and
      # instances with their relationship tuples. The API also deletes the relations of other
      # resources to it, and the role derivations that use them.
      #
      # @param resource [String] the key or ID of the resource
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(resource) = none(Routes::RESOURCES_DELETE, keys: { resource_id: resource })

      # Reads a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @return [Models::ResourceRead] the resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource
      # @raise [Error] if the call fails
      def get(resource)
        one(Routes::RESOURCES_GET, Models::ResourceRead, keys: { resource_id: resource })
      end

      # Reads one page of the resources.
      #
      # @param attributes [Hash] only resources that have all of these `type_attributes` with these
      #   values, such as `{ owner: 'billing' }`. A value is a text, a number, true or false. The
      #   API compares the text of the values, with the same case. So `true` also finds the text
      #   `"true"`, and `10` does not find a value that was saved as `10.0`.
      # @param include_built_in [Boolean] whether the list also has the resources that Permit
      #   defines itself
      # @param include_total_count [Boolean] whether the page has a `total_count`, which is nil
      #   without this. The API marks this parameter as deprecated.
      # @param search [String] only resources whose name or key has this text
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(attributes: UNSET, include_built_in: false, include_total_count: false,
               search: UNSET, page: 1, per_page: nil)
        page(Routes::RESOURCES_LIST, Models::ResourceRead, page, per_page,
             attributes: attributes, filters: { include_built_in:, include_total_count:, search: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.resources.all(attributes: { owner: 'billing' }).each { |found| puts found.key }
      #
      # @param attributes [Hash] only resources that have all of these `type_attributes` with these
      #   values, such as `{ owner: 'billing' }`. A value is a text, a number, true or false. The
      #   API compares the text of the values, with the same case. So `true` also finds the text
      #   `"true"`, and `10` does not find a value that was saved as `10.0`.
      # @param include_built_in [Boolean] whether the list also has the resources that Permit
      #   defines itself
      # @param include_total_count [Boolean] whether to ask for the total count with each page. A
      #   loop does not need it. The API marks this parameter as deprecated.
      # @param search [String] only resources whose name or key has this text
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(attributes: UNSET, include_built_in: false, include_total_count: false, search: UNSET,
              page: 1, per_page: nil)
        pages(Routes::RESOURCES_LIST, Models::ResourceRead, page, per_page,
              attributes: attributes, filters: { include_built_in:, include_total_count:, search: })
      end

      # Replaces the definition of a resource, or creates the resource if there is none.
      #
      # This removes the actions that the new definition does not have, and the permissions to
      # perform them. Leaving out the URN resets it. The description, type attributes, attributes,
      # roles and relations stay as they are when the new definition leaves them out. When it has
      # attributes, roles or relations, they replace all old ones, as in {#update}.
      #
      # @param resource [String] the key or ID of the resource
      # @param replacement [Models::ResourceReplace, Hash] the new definition
      # @param fields the same as keywords, in place of `replacement`
      # @return [Models::ResourceRead] the resource after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the definition names another resource, a role or a permission that
      #   does not exist
      # @raise [Error] if the call fails
      def replace(resource, replacement = UNSET, **fields)
        one(Routes::RESOURCES_REPLACE, Models::ResourceRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceReplace, replacement, fields, 'replacement'))
      end

      # Changes a resource. Fields that the update leaves out stay as they are, and each field that
      # it has replaces the whole old value.
      #
      # So new actions, attributes, roles or relations must name all that the resource is to keep.
      # The API deletes the others, with all that {ResourceActions#delete},
      # {ResourceAttributes#delete}, {ResourceRoles#delete} and {ResourceRelations#delete} delete,
      # and users can lose access. One that stays keeps the fields that its new definition leaves
      # out. For the `granted_to` of a role, see {Models::DerivedRoleBlockEdit}. A relation that
      # stays gets a new description from the API, which replaces your own.
      #
      # To add one of them and keep the others, use {ResourceActions#create},
      # {ResourceAttributes#create}, {ResourceRoles#create} or {ResourceRelations#create}.
      #
      # @param resource [String] the key or ID of the resource
      # @param update [Models::ResourceUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceRead] the resource after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource, or the update names another resource, a
      #   role or a permission that does not exist
      # @raise [Error] if the call fails
      def update(resource, update = UNSET, **fields)
        one(Routes::RESOURCES_UPDATE, Models::ResourceRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceUpdate, update, fields, 'update'))
      end
    end
  end
end
