# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The users of an environment, and their roles. A method that acts on one user takes the key or
    # the ID of the user. To list or change the roles of several users, see
    # {Permit::Services::RoleAssignments#bulk_assign}.
    class Users < Internal::Service
      include Internal::WaitsForSync

      # @!method wait_for_sync(seconds, policy: nil)
      #   Returns a copy of the service whose calls wait until the PDP container has the change. The
      #   calls that can wait are {#assign_role}, {#create}, {#sync}, {#unassign_role} and
      #   {#update}. The others raise a {StateError}, except {#get_assigned_roles}, which does not
      #   use the PDP.
      #
      #       permit.users.wait_for_sync(5).assign_role('jane', role: 'editor', tenant: 'acme')
      #
      #   @param seconds [Numeric] the longest wait. It is added to the time limit of the call.
      #   @param policy [Symbol, String, nil] what happens after that time: `:ignore` answers as if
      #     the change had arrived, and `:fail` raises an {ApiError} with the status 424. The
      #     change is made in both cases. With nil, it is the `sync_policy` of the client.
      #   @return [Users]
      #   @raise [StateError] if the client was created without `facts_via_pdp: true`
      #   @raise [ArgumentError] if an argument is not valid

      # Assigns a role to a user, or returns the assignment that exists already. It needs a tenant,
      # a resource instance or both. With both, a resource instance that does not exist is created
      # in the tenant, unless it is given by its ID.
      #
      #     permit.users.assign_role('jane', role: 'editor', tenant: 'acme')
      #
      # @param user [String] the key or ID of the user
      # @param role [Models::UserRoleCreate, Hash] the role, and where the user gets it
      # @param fields the same as keywords, in place of `role`
      # @return [Models::RoleAssignmentRead] the assignment as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource instance is in another tenant, or if another call for
      #   the same assignment runs at the same moment
      # @raise [NotFoundError] if there is no such user, role, tenant or resource instance
      # @raise [Error] if the call fails
      def assign_role(user, role = UNSET, **fields)
        one(Routes::USERS_ASSIGN_ROLE, Models::RoleAssignmentRead,
            keys: { user_id: user }, body: body(Models::UserRoleCreate, role, fields, 'role'))
      end

      # Creates users, as {#create} does. If the call fails with an error of
      # the API, for example because one user exists already, it creates none of them.
      #
      # @param users [Array<Models::UserCreate, Hash>] the users, at least one. The API limits how
      #   many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a user with one of the keys, or a role assignment
      #   names a resource instance that is in another tenant
      # @raise [ForbiddenError] if there are more users than the API allows in one call, or the API
      #   key may not create users
      # @raise [NotFoundError] if a role assignment names a role, a tenant or a resource that does
      #   not exist
      # @raise [Error] if the call fails
      def bulk_create(users)
        none(Routes::USERS_BULK_CREATE,
             body: { 'operations' => bodies(Models::UserCreate, users, 'users') })
      end

      # Deletes users with everything that belongs to them, such as their role assignments. Users
      # that do not exist are skipped, and the API does not say which or how many those were.
      #
      # @param users [Array<String>] the keys or IDs of the users, at least one. The API limits how
      #   many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if there are more users than the API allows in one call, or the API
      #   key may not delete users
      # @raise [Error] if the call fails
      def bulk_delete(users)
        none(Routes::USERS_BULK_DELETE, body: { 'idents' => texts(users, 'users') })
      end

      # Creates each user that does not exist, and updates each one that does, as {#sync} does.
      # Fields that a definition leaves out stay as they are, and no role is removed. If the call
      # fails with an error of the API, it changes nothing.
      #
      # @param users [Array<Models::UserCreate, Hash>] the users, at least one, each key once. The
      #   API limits how many one call takes, see
      #   [the docs](https://docs.permit.io/how-to/bulk-operations#bulk-limits).
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if a role assignment names a resource instance that is in another
      #   tenant
      # @raise [ForbiddenError] if there are more users or role assignments than the API allows in
      #   one call, or the API key may not update users
      # @raise [NotFoundError] if a role assignment names a role, a tenant or a resource that does
      #   not exist
      # @raise [Error] if the call fails
      def bulk_replace(users)
        none(Routes::USERS_BULK_REPLACE,
             body: { 'operations' => bodies(Models::UserCreate, users, 'users') })
      end

      # Creates a user, with the role assignments that it has.
      #
      # With {#wait_for_sync}, the wait is for the user. A role can reach the PDP later, such as one
      # on a resource instance. To wait for a role, use {#assign_role}.
      #
      # @param user [Models::UserCreate, Hash] the user to create
      # @param fields the same as keywords, in place of `user`
      # @return [Models::UserRead] the user as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a user with this key, or a role assignment names
      #   a resource instance that is in another tenant
      # @raise [NotFoundError] if a role assignment names a role, a tenant or a resource that does
      #   not exist
      # @raise [Error] if the call fails
      def create(user = UNSET, **fields)
        one(Routes::USERS_CREATE, Models::UserRead,
            body: body(Models::UserCreate, user, fields, 'user'))
      end

      # Deletes a user with everything that belongs to it, such as its role assignments.
      #
      # @param user [String] the key or ID of the user
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such user, unless an earlier attempt of this call may
      #   have deleted it
      # @raise [Error] if the call fails
      def delete(user) = none(Routes::USERS_DELETE, keys: { user_id: user })

      # Reads a user.
      #
      # @param user [String] the key or ID of the user
      # @return [Models::UserRead] the user
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such user
      # @raise [Error] if the call fails
      def get(user) = one(Routes::USERS_GET, Models::UserRead, keys: { user_id: user })

      # Reads one page of the users.
      #
      #     editors = permit.users.list(role: 'editor', page: 1, per_page: 50)
      #     puts "#{editors.items.size} of #{editors.total_count}"
      #     editors.each { |user| puts user.key }
      #
      # {#all} reads the pages one after the other.
      #
      # @param include_resource_instance_roles [Boolean] whether the tenants of each user also hold
      #   the roles of the user on resource instances
      # @param role [String] only users who have this role in a tenant, by its key or ID. Roles on
      #   resource instances do not count. An empty text lists the users who have no role at all,
      #   also none on a resource instance.
      # @param search [String] only users whose key, email, first name or last name has this text,
      #   in upper or lower case
      # @param search_operator [String] where the text of `search` has to be, one of
      #   {Models::SearchOperator}. The default is `contains`.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::UserRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(include_resource_instance_roles: false, role: UNSET, search: UNSET,
               search_operator: UNSET, page: 1, per_page: nil)
        page(Routes::USERS_LIST, Models::UserRead, page, per_page,
             filters: { include_resource_instance_roles:, role:, search:, search_operator: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.users.all(role: 'editor').each { |user| puts user.key }
      #
      # @param include_resource_instance_roles [Boolean] whether the tenants of each user also hold
      #   the roles of the user on resource instances
      # @param role [String] only users who have this role in a tenant, by its key or ID. Roles on
      #   resource instances do not count. An empty text lists the users who have no role at all,
      #   also none on a resource instance.
      # @param search [String] only users whose key, email, first name or last name has this text,
      #   in upper or lower case
      # @param search_operator [String] where the text of `search` has to be, one of
      #   {Models::SearchOperator}. The default is `contains`.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::UserRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(include_resource_instance_roles: false, role: UNSET, search: UNSET,
              search_operator: UNSET, page: 1, per_page: nil)
        pages(Routes::USERS_LIST, Models::UserRead, page, per_page,
              filters: { include_resource_instance_roles:, role:, search:, search_operator: })
      end

      # Creates a user, or updates the one with the same key. Use this when a user logs in, for
      # example.
      #
      #     permit.users.sync(key: 'jane', email: 'jane@example.com').created? # => true
      #
      # Fields of an existing user that the new definition leaves out stay as they are, and new
      # attributes replace all old ones. The role assignments of the definition are added to those
      # that the user has. This never removes a role, see {#unassign_role}.
      #
      # With {#wait_for_sync}, the wait is for the user. A role can reach the PDP later, such as one
      # on a resource instance. To wait for a role, use {#assign_role}.
      #
      # @param user [Models::UserCreate, Hash] the user to create or update
      # @param fields the same as keywords, in place of `user`
      # @return [UserSyncResult] the user after the change, and whether it is new. After a lost
      #   reply or a conflict, it can count as not new although this call created it.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if a role assignment names a resource instance that is in another
      #   tenant
      # @raise [NotFoundError] if a role assignment names a role, a tenant or a resource that does
      #   not exist
      # @raise [Error] if the call fails
      def sync(user = UNSET, **fields)
        user = made(Models::UserCreate, user, fields, 'user')
        call = Call.new(route: Routes::USERS_SYNC, keys: { user_id: user.key }, body: user.dump)
        found, status = @api.with_status(call, Models::UserRead)
        UserSyncResult.new(user: found, created: status == 201)
      end

      # Removes a role from a user.
      #
      # @param user [String] the key or ID of the user
      # @param role [Models::UserRoleRemove, Hash] the role, and where the user has it
      # @param fields the same as keywords, in place of `role`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the user does not have this role there, also if an earlier attempt
      #   of this call may have removed it
      # @raise [Error] if the call fails
      def unassign_role(user, role = UNSET, **fields)
        none(Routes::USERS_UNASSIGN_ROLE,
             keys: { user_id: user }, body: body(Models::UserRoleRemove, role, fields, 'role'))
      end

      # Changes a user. Fields that the update leaves out stay as they are, and new attributes
      # replace all old ones.
      #
      # @param user [String] the key or ID of the user
      # @param update [Models::UserUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::UserRead] the user after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such user
      # @raise [Error] if the call fails
      def update(user, update = UNSET, **fields)
        one(Routes::USERS_UPDATE, Models::UserRead,
            keys: { user_id: user }, body: body(Models::UserUpdate, update, fields, 'update'))
      end

      # Reads all role assignments of a user, in all tenants or in one, with those on resource
      # instances. It is {RoleAssignments#all} with the user as the filter. It always asks the API,
      # also if the facts of the client go through the PDP.
      #
      # @param user [String] the key or ID of the user
      # @param tenant [String] only roles in this tenant, by its key or ID
      # @return [Pages<Models::RoleAssignmentRead>] the role assignments
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def get_assigned_roles(user, tenant: UNSET)
        # As filters, both could also be a list, and a user that is not given would mean every user.
        user = Types.text(user, 'user')
        tenant = Types.text(tenant, 'tenant') unless [nil, UNSET].include?(tenant)
        RoleAssignments.new(@api.api).all(user: user, tenant: tenant)
      end
    end
  end
end
