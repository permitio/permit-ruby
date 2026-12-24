# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The relationship tuples of an environment. A tuple connects two resource instances with a
    # relation: the subject `folder:f1` is the `parent` of the object `document:doc-1`. For the
    # relations themselves, see {Permit::Services::ResourceRelations#create}.
    class RelationshipTuples < Internal::Service
      include Internal::WaitsForSync

      # @!method wait_for_sync(seconds, policy: nil)
      #   Returns a copy of the service whose calls wait until the PDP container has the change. A
      #   call that cannot wait raises a {StateError}.
      #
      #   @param seconds [Numeric] the longest wait. It is added to the time limit of the call.
      #   @param policy [Symbol, String, nil] what happens after that time: `:ignore` answers as if
      #     the change had arrived, and `:fail` raises an {ApiError} with the status 424. The
      #     change is made in both cases. With nil, it is the `sync_policy` of the client.
      #   @return [RelationshipTuples]
      #   @raise [StateError] if the client was created without `facts_via_pdp: true`
      #   @raise [ArgumentError] if an argument is not valid

      # Creates relationship tuples, as {Permit::Services::RelationshipTuples#create} does. Those
      # that exist already stay as they are. If the call fails with an error of the API, it creates
      # nothing.
      #
      # @param tuples [Array<Models::RelationshipTupleCreate, Hash>] the tuples, at least one and at
      #   most 1000. If neither instance of a tuple exists, it needs the key of a tenant, because
      #   the API does not take an ID here.
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if a tuple names a relation that does not exist
      # @raise [Error] if the call fails
      def bulk_create(tuples)
        none(Routes::RELATIONSHIP_TUPLES_BULK_CREATE,
             body: { 'operations' => bodies(Models::RelationshipTupleCreate, tuples, 'tuples') })
      end

      # Deletes relationship tuples. Tuples that do not exist between two instances that do are
      # skipped.
      #
      # @param tuples [Array<Models::RelationshipTupleDelete, Hash>] the tuples, at least one and at
      #   most 1000
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if a tuple names a subject, a relation or an object that does not
      #   exist. The call then deletes nothing.
      # @raise [Error] if the call fails
      def bulk_delete(tuples)
        none(Routes::RELATIONSHIP_TUPLES_BULK_DELETE,
             body: { 'idents' => bodies(Models::RelationshipTupleDelete, tuples, 'tuples') })
      end

      # Creates a relationship tuple, or returns the one that exists already. A resource instance
      # that does not exist is created too. If neither exists, the tuple needs a tenant.
      #
      # If one of the two instances exists, the other is created in the tenant of that one, so give
      # that tenant or none. The returned tuple names the tenant.
      #
      # @param tuple [Models::RelationshipTupleCreate, Hash] the tuple to create
      # @param fields the same as keywords, in place of `tuple`
      # @return [Models::RelationshipTupleRead] the tuple as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the two resources do not have such a relation
      # @raise [Error] if the call fails
      def create(tuple = UNSET, **fields)
        one(Routes::RELATIONSHIP_TUPLES_CREATE, Models::RelationshipTupleRead,
            body: body(Models::RelationshipTupleCreate, tuple, fields, 'tuple'))
      end

      # Deletes a relationship tuple. If both instances exist but the tuple does not, this does
      # nothing.
      #
      # @param tuple [Models::RelationshipTupleDelete, Hash] the tuple to delete
      # @param fields the same as keywords, in place of `tuple`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such subject, relation or object
      # @raise [Error] if the call fails
      def delete(tuple = UNSET, **fields)
        none(Routes::RELATIONSHIP_TUPLES_DELETE,
             body: body(Models::RelationshipTupleDelete, tuple, fields, 'tuple'))
      end

      # Reads one page of the relationship tuples. The page has no total count. To count the tuples,
      # use {Permit::Services::RelationshipTuples#list_detailed} with one item on the page.
      #
      # @param object [String] the resource instance, such as `document:doc-1`, or its ID. Lists
      #   only the tuples with an object.
      # @param object_type [String] the key or ID of the resource, such as `document`. Lists only
      #   the tuples whose object is an instance of a resource.
      # @param relation [String] the key or ID of the relation, such as `parent`. Lists only the
      #   tuples with a relation.
      # @param subject [String] the resource instance, such as `folder:f1`, or its ID. Lists only
      #   the tuples with a subject.
      # @param subject_type [String] the key or ID of the resource, such as `folder`. Lists only the
      #   tuples whose subject is an instance of a resource.
      # @param tenant [String] the key or ID of the tenant. Lists only the tuples in a tenant.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::RelationshipTupleRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(object: UNSET, object_type: UNSET, relation: UNSET, subject: UNSET,
               subject_type: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::RELATIONSHIP_TUPLES_LIST, Models::RelationshipTupleRead, page, per_page,
             filters: { object:, object_type:, relation:, subject:, subject_type:, tenant: })
      end

      # Reads all pages of {Permit::Services::RelationshipTuples#list}, each one when a loop gets
      # there.
      #
      # @param object [String] the resource instance, such as `document:doc-1`, or its ID. Lists
      #   only the tuples with an object.
      # @param object_type [String] the key or ID of the resource, such as `document`. Lists only
      #   the tuples whose object is an instance of a resource.
      # @param relation [String] the key or ID of the relation, such as `parent`. Lists only the
      #   tuples with a relation.
      # @param subject [String] the resource instance, such as `folder:f1`, or its ID. Lists only
      #   the tuples with a subject.
      # @param subject_type [String] the key or ID of the resource, such as `folder`. Lists only the
      #   tuples whose subject is an instance of a resource.
      # @param tenant [String] the key or ID of the tenant. Lists only the tuples in a tenant.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::RelationshipTupleRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(object: UNSET, object_type: UNSET, relation: UNSET, subject: UNSET,
              subject_type: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::RELATIONSHIP_TUPLES_LIST, Models::RelationshipTupleRead, page, per_page,
              filters: { object:, object_type:, relation:, subject:, subject_type:, tenant: })
      end

      # Reads one page of the relationship tuples, with the details of the subject, the relation,
      # the object and the tenant of each.
      #
      # @param object [String] the resource instance, such as `document:doc-1`, or its ID. Lists
      #   only the tuples with an object.
      # @param object_type [String] the key or ID of the resource, such as `document`. Lists only
      #   the tuples whose object is an instance of a resource.
      # @param relation [String] the key or ID of the relation, such as `parent`. Lists only the
      #   tuples with a relation.
      # @param subject [String] the resource instance, such as `folder:f1`, or its ID. Lists only
      #   the tuples with a subject.
      # @param subject_type [String] the key or ID of the resource, such as `folder`. Lists only the
      #   tuples whose subject is an instance of a resource.
      # @param tenant [String] the key or ID of the tenant. Lists only the tuples in a tenant.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::RelationshipTupleDetailedRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_detailed(object: UNSET, object_type: UNSET, relation: UNSET, subject: UNSET,
                        subject_type: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::RELATIONSHIP_TUPLES_LIST_DETAILED, Models::RelationshipTupleDetailedRead, page,
             per_page,
             filters: { object:, object_type:, relation:, subject:, subject_type:, tenant: })
      end

      # Reads all pages of {Permit::Services::RelationshipTuples#list_detailed}, each one when a
      # loop gets there.
      #
      # @param object [String] the resource instance, such as `document:doc-1`, or its ID. Lists
      #   only the tuples with an object.
      # @param object_type [String] the key or ID of the resource, such as `document`. Lists only
      #   the tuples whose object is an instance of a resource.
      # @param relation [String] the key or ID of the relation, such as `parent`. Lists only the
      #   tuples with a relation.
      # @param subject [String] the resource instance, such as `folder:f1`, or its ID. Lists only
      #   the tuples with a subject.
      # @param subject_type [String] the key or ID of the resource, such as `folder`. Lists only the
      #   tuples whose subject is an instance of a resource.
      # @param tenant [String] the key or ID of the tenant. Lists only the tuples in a tenant.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::RelationshipTupleDetailedRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_detailed(object: UNSET, object_type: UNSET, relation: UNSET, subject: UNSET,
                       subject_type: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::RELATIONSHIP_TUPLES_LIST_DETAILED, Models::RelationshipTupleDetailedRead,
              page, per_page,
              filters: { object:, object_type:, relation:, subject:, subject_type:, tenant: })
      end
    end
  end
end
