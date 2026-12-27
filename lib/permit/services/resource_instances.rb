# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The resource instances of an environment, which are the objects to protect, such as one
    # document in a tenant. A method that acts on one instance takes it with its resource, such as
    # `document:doc-1`, or takes its ID.
    #
    # Attributes take numbers from -2^63 to 2^64-1. Send a larger number as text. An integer keeps
    # every digit, and a decimal is rounded to 64-bit floating point.
    class ResourceInstances < Internal::Service
      include Internal::WaitsForSync

      # @!method wait_for_sync(seconds, policy: nil)
      #   Returns a copy of the service whose calls wait until the PDP container has the change. The
      #   calls that can wait are {#create} and {#update}. The others raise a {StateError}.
      #
      #       instances = permit.resource_instances.wait_for_sync(5)
      #       instances.create(key: 'doc-1', resource: 'document', tenant: 'acme')
      #
      #   @param seconds [Numeric] the longest wait. It is added to the time limit of the call.
      #   @param policy [Symbol, String, nil] what happens after that time: `:ignore` answers as if
      #     the change had arrived, and `:fail` raises an {ApiError} with the status 424. The
      #     change is made in both cases. With nil, it is the `sync_policy` of the client.
      #   @return [ResourceInstances]
      #   @raise [StateError] if the client was created without `facts_via_pdp: true`
      #   @raise [ArgumentError] if an argument is not valid

      # Deletes resource instances, as {#delete} does. Those that do not exist are skipped.
      #
      # @param instances [Array<String>] the instances, at least one, each with its resource, such
      #   as `document:doc-1`. The API does not take IDs here. The API limits how many one call
      #   takes, see [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if an instance names a resource that does not exist. The call then
      #   deletes nothing.
      # @raise [Error] if the call fails
      def bulk_delete(instances)
        none(Routes::RESOURCE_INSTANCES_BULK_DELETE,
             body: { 'idents' => texts(instances, 'instances') })
      end

      # Creates each resource instance that does not exist, and replaces the attributes of each one
      # that does. An instance that exists loses its attributes if the new definition leaves them
      # out, and stays in its tenant even if the new definition names another. If the call fails
      # with an error of the API, it changes nothing.
      #
      # @param instances [Array<Models::ResourceInstanceCreate, Hash>] the instances, at least one,
      #   and each instance only once. Each has the keys of its resource and its tenant, because the
      #   API does not take IDs here. The API limits how many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if an instance names a resource or a tenant that does not exist
      # @raise [Error] if the call fails
      def bulk_replace(instances)
        operations = bodies(Models::ResourceInstanceCreate, instances, 'instances')
        none(Routes::RESOURCE_INSTANCES_BULK_REPLACE, body: { 'operations' => operations })
      end

      # Creates a resource instance.
      #
      #     permit.resource_instances.create(key: 'doc-1', resource: 'document', tenant: 'acme')
      #
      # @param instance [Models::ResourceInstanceCreate, Hash] the instance to create
      # @param fields the same as keywords, in place of `instance`
      # @return [Models::ResourceInstanceRead] the instance as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has an instance with this key
      # @raise [NotFoundError] if there is no such resource or tenant
      # @raise [Error] if the call fails
      def create(instance = UNSET, **fields)
        one(Routes::RESOURCE_INSTANCES_CREATE, Models::ResourceInstanceRead,
            body: body(Models::ResourceInstanceCreate, instance, fields, 'instance'))
      end

      # Deletes a resource instance, with its relationship tuples and the assignments of roles on
      # it.
      #
      # @param instance [String] the instance, such as `document:doc-1`, or its ID
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such instance, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(instance)
        none(Routes::RESOURCE_INSTANCES_DELETE, keys: { instance_id: instance })
      end

      # Reads a resource instance.
      #
      # @param instance [String] the instance, such as `document:doc-1`, or its ID
      # @return [Models::ResourceInstanceRead] the instance
      # @raise [ArgumentError] if an argument is not valid, or is `detailed` alone, because the API
      #   reads that path as {#list_detailed}. Nothing is sent then.
      # @raise [NotFoundError] if there is no such instance
      # @raise [Error] if the call fails
      def get(instance)
        if Types.text(instance, 'instance_id') == 'detailed'
          raise ArgumentError, "instance_id is 'detailed', and the API reads that path as " \
                               'list_detailed. Name the instance with its resource, such as ' \
                               'document:detailed.'
        end

        one(Routes::RESOURCE_INSTANCES_GET, Models::ResourceInstanceRead,
            keys: { instance_id: instance })
      end

      # Reads one page of the resource instances, without their relationships. The page has no total
      # count. To count the instances, use {#list_detailed} with one item on the page.
      #
      # @param resource [String] only the instances of this resource, by its key or ID, such as
      #   `document`
      # @param search [String, Array<String>] only the instances whose key contains one of these
      #   texts, in upper or lower case, or whose ID is one of them. At most 25. A key is given
      #   without its resource, such as `doc-1`. {#list_detailed} finds only equal keys.
      # @param tenant [String] only the instances in this tenant, by its key or ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceInstanceRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::RESOURCE_INSTANCES_LIST, Models::ResourceInstanceRead, page, per_page,
             filters: { resource:, search:, tenant: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.resource_instances.all(resource: 'document').each { |one| puts one.key }
      #
      # @param resource [String] only the instances of this resource, by its key or ID, such as
      #   `document`
      # @param search [String, Array<String>] only the instances whose key contains one of these
      #   texts, in upper or lower case, or whose ID is one of them. At most 25. A key is given
      #   without its resource, such as `doc-1`. {#all_detailed} finds only equal keys.
      # @param tenant [String] only the instances in this tenant, by its key or ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceInstanceRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::RESOURCE_INSTANCES_LIST, Models::ResourceInstanceRead, page, per_page,
              filters: { resource:, search:, tenant: })
      end

      # Reads one page of the resource instances, with their relationships.
      #
      #     permit.resource_instances.list_detailed(per_page: 1).total_count # => 42
      #
      # @param resource [String] only the instances of this resource, by its key or ID, such as
      #   `document`
      # @param search [String, Array<String>] only the instances with one of these keys or IDs. At
      #   most 100. A key is given without its resource, such as `doc-1`. {#list} also finds a part
      #   of a key.
      # @param tenant [String] only the instances in this tenant, by its key or ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceInstanceDetailedRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_detailed(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::RESOURCE_INSTANCES_LIST_DETAILED, Models::ResourceInstanceDetailedRead,
             page, per_page, filters: { resource:, search:, tenant: })
      end

      # Reads all pages of {#list_detailed}, each one when a loop gets there.
      #
      # @param resource [String] only the instances of this resource, by its key or ID, such as
      #   `document`
      # @param search [String, Array<String>] only the instances with one of these keys or IDs. At
      #   most 100. A key is given without its resource, such as `doc-1`. {#all} also finds a part
      #   of a key.
      # @param tenant [String] only the instances in this tenant, by its key or ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceInstanceDetailedRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_detailed(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::RESOURCE_INSTANCES_LIST_DETAILED, Models::ResourceInstanceDetailedRead,
              page, per_page, filters: { resource:, search:, tenant: })
      end

      # Changes the attributes of a resource instance. New attributes replace all old ones, and nil
      # removes them all.
      #
      # @param instance [String] the instance, such as `document:doc-1`, or its ID
      # @param update [Models::ResourceInstanceUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceInstanceRead] the instance after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such instance
      # @raise [Error] if the call fails
      def update(instance, update = UNSET, **fields)
        one(Routes::RESOURCE_INSTANCES_UPDATE, Models::ResourceInstanceRead,
            keys: { instance_id: instance },
            body: body(Models::ResourceInstanceUpdate, update, fields, 'update'))
      end
    end
  end
end
