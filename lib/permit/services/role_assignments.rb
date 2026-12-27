# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The role assignments of an environment. An assignment gives a user a role in a tenant, or on
    # one resource instance. For the roles of a single user, see also {Users#assign_role} and
    # {Users#get_assigned_roles}.
    #
    # The first role in a tenant also makes the user a member of the tenant, and removing the last
    # one ends the membership.
    class RoleAssignments < Internal::Service
      include Internal::WaitsForSync

      # @!method wait_for_sync(seconds, policy: nil)
      #   Returns a copy of the service whose calls wait until the PDP container has the change. The
      #   calls that can wait are {#assign} and {#unassign}. The others raise a {StateError}.
      #
      #       assignments = permit.role_assignments.wait_for_sync(5)
      #       assignments.assign(user: 'jane', role: 'editor', tenant: 'acme')
      #
      #   @param seconds [Numeric] the longest wait. It is added to the time limit of the call.
      #   @param policy [Symbol, String, nil] what happens after that time: `:ignore` answers as if
      #     the change had arrived, and `:fail` raises an {ApiError} with the status 424. The
      #     change is made in both cases. With nil, it is the `sync_policy` of the client.
      #   @return [RoleAssignments]
      #   @raise [StateError] if the client was created without `facts_via_pdp: true`
      #   @raise [ArgumentError] if an argument is not valid

      # Assigns a role to a user, or returns the assignment that exists already. It needs a tenant,
      # a resource instance or both. With both, a resource instance that does not exist is created
      # in the tenant, unless it is given by its ID.
      #
      #     permit.role_assignments.assign(user: 'jane', role: 'editor', tenant: 'acme')
      #
      # @param assignment [Models::RoleAssignmentCreate, Hash] the assignment to create
      # @param fields the same as keywords, in place of `assignment`
      # @return [Models::RoleAssignmentRead] the assignment as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource instance is in another tenant, or if another call for
      #   the same assignment runs at the same moment
      # @raise [NotFoundError] if there is no such user, role, tenant or resource instance
      # @raise [Error] if the call fails
      def assign(assignment = UNSET, **fields)
        one(Routes::ROLE_ASSIGNMENTS_ASSIGN, Models::RoleAssignmentRead,
            body: body(Models::RoleAssignmentCreate, assignment, fields, 'assignment'))
      end

      # Assigns roles to users, as {#assign} does, and sets what happens to an assignment whose user
      # does not exist. If the call fails with an error of the API, it assigns nothing.
      #
      #     permit.role_assignments.bulk_assign(
      #       [{ user: 'jane', role: 'editor', tenant: 'acme' },
      #        { user: 'joe', role: 'viewer', tenant: 'acme' }],
      #       missing_users: 'create'
      #     )
      #
      # With the policy `ignore`, the call succeeds even if it skips assignments. Compare the count
      # in the report with the number of assignments. The report does not say which ones were
      # skipped, and does not tell them from those that existed already. The API still creates the
      # resource instances of skipped assignments, if they do not exist.
      #
      # The client sends the request again after a server error or a lost reply. The count is that
      # of the last request, and leaves out what an earlier one assigned.
      #
      # @param assignments [Array<Models::RoleAssignmentCreate, Hash>] the assignments, at least
      #   one. One on a resource instance that does not exist needs the key of a tenant, because the
      #   API does not take an ID here. The API limits how many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @param missing_users [String] what happens to an assignment whose user does not exist, one
      #   of {Models::MissingUserPolicy}: `fail` fails the call, `ignore` skips the assignment, and
      #   `create` creates the user. The default is `fail`.
      # @return [Models::BulkRoleAssignmentReport] how many assignments are new
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if a resource instance is in another tenant
      # @raise [ForbiddenError] if there are more assignments than the API allows in one call, or
      #   the API key may not assign roles
      # @raise [NotFoundError] if there is no such role or tenant, no resource instance with the
      #   given ID, or no such user with the policy `fail`
      # @raise [Error] if the call fails, for example with the status 400 because there is no
      #   resource instance with the given key, and the assignment has no tenant
      def bulk_assign(assignments, missing_users: 'fail')
        one(Routes::ROLE_ASSIGNMENTS_BULK_ASSIGN, Models::BulkRoleAssignmentReport,
            body: bodies(Models::RoleAssignmentCreate, assignments, 'assignments'),
            query: { 'missing_user_policy' => Types::ENUM.cast(missing_users, 'missing_users') })
      end

      # Removes roles from users. Assignments that do not exist are skipped, and the call still
      # succeeds. Compare the count in the report with the number of assignments. The report does
      # not say which ones were skipped.
      #
      # An assignment on a resource instance is skipped only if the instance exists. If the tenant
      # of one assignment does not have the instance, for example because it was deleted, the call
      # raises a {NotFoundError} and removes none of the roles. Deleting an instance also removes
      # the roles on it, so leave out assignments on deleted instances.
      #
      # The client sends the request again after a server error or a lost reply. The report then
      # does not count what an earlier request removed.
      #
      # @param assignments [Array<Models::RoleAssignmentRemove, Hash>] the assignments, at least
      #   one. The API limits how many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [Models::BulkRoleUnassignmentReport] how many assignments were removed
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if there are more assignments than the API allows in one call, or
      #   the API key may not remove roles
      # @raise [NotFoundError] if a resource instance does not exist in the tenant of its
      #   assignment. The call then removes nothing.
      # @raise [Error] if the call fails
      def bulk_unassign(assignments)
        one(Routes::ROLE_ASSIGNMENTS_BULK_UNASSIGN, Models::BulkRoleUnassignmentReport,
            body: bodies(Models::RoleAssignmentRemove, assignments, 'assignments'))
      end

      # Reads one page of the role assignments, with those on resource instances.
      #
      # @param include_total_count [Boolean] whether the page has the total count, which is missing
      #   without this. {#list_detailed} always gives it. The API marks this parameter as
      #   deprecated.
      # @param resource [String] only assignments on the instances of this resource, such as
      #   `document`, by its key or ID
      # @param resource_instance [String] only assignments on this resource instance, named as
      #   `document:doc-1` or by its ID. The call fails with a {NotFoundError} if there is no such
      #   instance. Set at most one tenant with it, because the API looks for the instance only in
      #   the last one.
      # @param role [String, Array<String>] only assignments of this role, or of one of up to 100
      #   roles, by their keys or IDs
      # @param tenant [String, Array<String>] only assignments in this tenant, or in one of up to
      #   100 tenants, by their keys or IDs
      # @param user [String, Array<String>] only assignments of this user, or of one of up to 100
      #   users, by their keys or IDs
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 1000. The API gives 30 by
      #   default.
      # @return [Page<Models::RoleAssignmentRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or resource instance to filter by
      # @raise [Error] if the call fails
      def list(include_total_count: false, resource: UNSET, resource_instance: UNSET, role: UNSET,
               tenant: UNSET, user: UNSET, page: 1, per_page: nil)
        page(Routes::ROLE_ASSIGNMENTS_LIST, Models::RoleAssignmentRead, page, per_page,
             filters: {
               include_total_count:, resource:, resource_instance:, role:, tenant:, user:
             })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.role_assignments.all(tenant: 'acme', role: %w[editor viewer]).each do |held|
      #       puts "#{held.user} is #{held.role}"
      #     end
      #
      # @param include_total_count [Boolean] whether each request asks for the total count. A loop
      #   does not get it, so leave this out. The API marks this parameter as deprecated.
      # @param resource [String] only assignments on the instances of this resource, such as
      #   `document`, by its key or ID
      # @param resource_instance [String] only assignments on this resource instance, named as
      #   `document:doc-1` or by its ID. The call fails with a {NotFoundError} if there is no such
      #   instance. Set at most one tenant with it, because the API looks for the instance only in
      #   the last one.
      # @param role [String, Array<String>] only assignments of this role, or of one of up to 100
      #   roles, by their keys or IDs
      # @param tenant [String, Array<String>] only assignments in this tenant, or in one of up to
      #   100 tenants, by their keys or IDs
      # @param user [String, Array<String>] only assignments of this user, or of one of up to 100
      #   users, by their keys or IDs
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   1000.
      # @return [Pages<Models::RoleAssignmentRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or resource instance to filter by
      # @raise [Error] if the call fails
      def all(include_total_count: false, resource: UNSET, resource_instance: UNSET, role: UNSET,
              tenant: UNSET, user: UNSET, page: 1, per_page: nil)
        pages(Routes::ROLE_ASSIGNMENTS_LIST, Models::RoleAssignmentRead, page, per_page,
              filters: {
                include_total_count:, resource:, resource_instance:, role:, tenant:, user:
              })
      end

      # Reads one page of the role assignments, with the details of the user, the role, the tenant
      # and the resource instance of each.
      #
      # @param resource [String] only assignments on the instances of this resource, such as
      #   `document`, by its key or ID
      # @param resource_instance [String] only assignments on this resource instance, named as
      #   `document:doc-1` or by its ID. The call fails with a {NotFoundError} if there is no such
      #   instance. Set at most one tenant with it, because the API looks for the instance only in
      #   the last one.
      # @param role [String, Array<String>] only assignments of this role, or of one of up to 100
      #   roles, by their keys or IDs
      # @param tenant [String, Array<String>] only assignments in this tenant, or in one of up to
      #   100 tenants, by their keys or IDs
      # @param user [String, Array<String>] only assignments of this user, or of one of up to 100
      #   users, by their keys or IDs
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 1000. The API gives 30 by
      #   default.
      # @return [Page<Models::RoleAssignmentDetailedRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or resource instance to filter by
      # @raise [Error] if the call fails
      def list_detailed(resource: UNSET, resource_instance: UNSET, role: UNSET, tenant: UNSET,
                        user: UNSET, page: 1, per_page: nil)
        page(Routes::ROLE_ASSIGNMENTS_LIST_DETAILED, Models::RoleAssignmentDetailedRead,
             page, per_page, filters: { resource:, resource_instance:, role:, tenant:, user: })
      end

      # Reads all pages of {#list_detailed}, each one when a loop gets there.
      #
      # The API leaves an assignment out of its page if the user or the role no longer exists. A
      # page that has only such assignments is empty and ends the loop, although others can follow.
      # This is most likely with small pages, so keep the default of 1000, or use {#all}, which has
      # these assignments too.
      #
      # @param resource [String] only assignments on the instances of this resource, such as
      #   `document`, by its key or ID
      # @param resource_instance [String] only assignments on this resource instance, named as
      #   `document:doc-1` or by its ID. The call fails with a {NotFoundError} if there is no such
      #   instance. Set at most one tenant with it, because the API looks for the instance only in
      #   the last one.
      # @param role [String, Array<String>] only assignments of this role, or of one of up to 100
      #   roles, by their keys or IDs
      # @param tenant [String, Array<String>] only assignments in this tenant, or in one of up to
      #   100 tenants, by their keys or IDs
      # @param user [String, Array<String>] only assignments of this user, or of one of up to 100
      #   users, by their keys or IDs
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   1000.
      # @return [Pages<Models::RoleAssignmentDetailedRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or resource instance to filter by
      # @raise [Error] if the call fails
      def all_detailed(resource: UNSET, resource_instance: UNSET, role: UNSET, tenant: UNSET,
                       user: UNSET, page: 1, per_page: nil)
        pages(Routes::ROLE_ASSIGNMENTS_LIST_DETAILED, Models::RoleAssignmentDetailedRead,
              page, per_page, filters: { resource:, resource_instance:, role:, tenant:, user: })
      end

      # Removes a role from a user.
      #
      #     permit.role_assignments.unassign(user: 'jane', role: 'editor', tenant: 'acme')
      #
      # @param assignment [Models::RoleAssignmentRemove, Hash] the assignment to remove
      # @param fields the same as keywords, in place of `assignment`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the user does not have this role there, also if an earlier attempt
      #   of this call may have removed it
      # @raise [Error] if the call fails
      def unassign(assignment = UNSET, **fields)
        none(Routes::ROLE_ASSIGNMENTS_UNASSIGN,
             body: body(Models::RoleAssignmentRemove, assignment, fields, 'assignment'))
      end
    end
  end
end
