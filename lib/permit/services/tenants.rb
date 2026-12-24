# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The tenants of an environment, and the users that belong to them. A method takes a tenant or a
    # user by key or ID.
    class Tenants < Internal::Service
      include Internal::WaitsForSync

      # @!method wait_for_sync(seconds, policy: nil)
      #   Returns a copy of the service whose calls wait until the PDP container has the change. A
      #   call that cannot wait raises a {StateError}.
      #
      #   @param seconds [Numeric] the longest wait. It is added to the time limit of the call.
      #   @param policy [Symbol, String, nil] what happens after that time: `:ignore` answers as if
      #     the change had arrived, and `:fail` raises an {ApiError} with the status 424. The
      #     change is made in both cases. With nil, it is the `sync_policy` of the client.
      #   @return [Tenants]
      #   @raise [StateError] if the client was created without `facts_via_pdp: true`
      #   @raise [ArgumentError] if an argument is not valid

      # Creates a user and adds it to a tenant. A role assignment of the user applies in the tenant
      # that it names, which can be another one, and adds the user to that tenant too.
      #
      # To add a user that exists already, assign it a role in the tenant with
      # {Permit::Services::Users#assign_role}.
      #
      # @param tenant [String] the key or ID of the tenant
      # @param user [Models::UserCreate, Hash] the user to create
      # @param fields the same as keywords, in place of `user`
      # @return [Models::UserRead] the user as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the environment already has a user with this key, in this tenant
      #   or not, or a role assignment names a resource instance that is in another tenant
      # @raise [NotFoundError] if there is no such tenant, or a role assignment names a role, a
      #   tenant or a resource that does not exist
      # @raise [Error] if the call fails
      def add_user(tenant, user = UNSET, **fields)
        one(Routes::TENANTS_ADD_USER, Models::UserRead,
            keys: { tenant_id: tenant }, body: body(Models::UserCreate, user, fields, 'user'))
      end

      # Creates tenants in one call. If the call fails with an error of the API, for example because
      # one tenant exists already, it creates none of them.
      #
      # @param tenants [Array<Models::TenantCreate, Hash>] the tenants, at least one
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a tenant with one of the keys
      # @raise [ForbiddenError] if there are more tenants than the API allows in one call, or the
      #   API key may not create tenants
      # @raise [Error] if the call fails
      def bulk_create(tenants)
        none(Routes::TENANTS_BULK_CREATE,
             body: { 'operations' => bodies(Models::TenantCreate, tenants, 'tenants') })
      end

      # Deletes tenants with all data that belongs to them. If one of them does not exist, the call
      # fails and deletes none, unlike {Permit::Services::Users#bulk_delete}.
      #
      # The client sends the request again after a server error or a lost reply. The call can then
      # fail with a not-found error although an earlier request deleted the tenants.
      #
      # @param tenants [Array<String>] the keys or IDs of the tenants, at least one, each tenant
      #   once
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if there are more tenants than the API allows in one call, or the
      #   API key may not delete tenants
      # @raise [NotFoundError] if one of the tenants does not exist
      # @raise [Error] if the call fails
      def bulk_delete(tenants)
        none(Routes::TENANTS_BULK_DELETE, body: { 'idents' => texts(tenants, 'tenants') })
      end

      # Creates a tenant.
      #
      # @param tenant [Models::TenantCreate, Hash] the tenant to create
      # @param fields the same as keywords, in place of `tenant`
      # @return [Models::TenantRead] the tenant as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a tenant with this key, even an identical one
      # @raise [Error] if the call fails
      def create(tenant = UNSET, **fields)
        one(Routes::TENANTS_CREATE, Models::TenantRead,
            body: body(Models::TenantCreate, tenant, fields, 'tenant'))
      end

      # Deletes a tenant with all data that belongs to it.
      #
      # @param tenant [String] the key or ID of the tenant
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such tenant, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(tenant) = none(Routes::TENANTS_DELETE, keys: { tenant_id: tenant })

      # Reads a tenant.
      #
      # @param tenant [String] the key or ID of the tenant
      # @return [Models::TenantRead] the tenant
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such tenant
      # @raise [Error] if the call fails
      def get(tenant) = one(Routes::TENANTS_GET, Models::TenantRead, keys: { tenant_id: tenant })

      # Reads one page of the tenants.
      #
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only tenants that have a
      #   value for an attribute, such as `attr_tier=gold`. Send one parameter for each attribute;
      #   the list has the tenants that match all of them. The API compares the text of the values,
      #   with the same case. So `true` also finds the text `"true"`, and `10` does not find a value
      #   that was saved as `10.0`.
      # @param include_total_count [Boolean] whether to ask for the total count of the page, which
      #   is missing without this. The API marks this parameter as deprecated.
      # @param search [String] lists only the tenants whose name or key has a text
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::TenantRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(attributes: UNSET, include_total_count: false, search: UNSET, page: 1, per_page: nil)
        page(Routes::TENANTS_LIST, Models::TenantRead, page, per_page,
             attributes: attributes, filters: { include_total_count:, search: })
      end

      # Reads all pages of {Permit::Services::Tenants#list}, each one when a loop gets there.
      #
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only tenants that have a
      #   value for an attribute, such as `attr_tier=gold`. Send one parameter for each attribute;
      #   the list has the tenants that match all of them. The API compares the text of the values,
      #   with the same case. So `true` also finds the text `"true"`, and `10` does not find a value
      #   that was saved as `10.0`.
      # @param include_total_count [Boolean] whether to ask for the total count of the page, which
      #   is missing without this. The API marks this parameter as deprecated.
      # @param search [String] lists only the tenants whose name or key has a text
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::TenantRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(attributes: UNSET, include_total_count: false, search: UNSET, page: 1, per_page: nil)
        pages(Routes::TENANTS_LIST, Models::TenantRead, page, per_page,
              attributes: attributes, filters: { include_total_count:, search: })
      end

      # Reads one page of the users of a tenant.
      #
      # @param tenant [String] the key or ID of the tenant
      # @param include_resource_instance_roles [Boolean] true to read them. Whether to read the
      #   roles that the users have on resource instances.
      # @param role [String] the key or ID of the role. An empty string lists the users of the
      #   tenant who have no role at all, also none in another tenant or on a resource instance.
      #   Lists only the users who have a role in the tenant. Roles on resource instances do not
      #   count.
      # @param search [String] lists only the users whose email, key, first name or last name has a
      #   text
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::UserRead>] the page, without users if there is no such tenant
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_tenant_users(tenant, include_resource_instance_roles: false, role: UNSET,
                            search: UNSET, page: 1, per_page: nil)
        page(Routes::TENANTS_LIST_TENANT_USERS, Models::UserRead, page, per_page,
             keys: { tenant_id: tenant },
             filters: { include_resource_instance_roles:, role:, search: })
      end

      # Reads all pages of {Permit::Services::Tenants#list_tenant_users}, each one when a loop gets
      # there.
      #
      # @param tenant [String] the key or ID of the tenant
      # @param include_resource_instance_roles [Boolean] true to read them. Whether to read the
      #   roles that the users have on resource instances.
      # @param role [String] the key or ID of the role. An empty string lists the users of the
      #   tenant who have no role at all, also none in another tenant or on a resource instance.
      #   Lists only the users who have a role in the tenant. Roles on resource instances do not
      #   count.
      # @param search [String] lists only the users whose email, key, first name or last name has a
      #   text
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::UserRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_tenant_users(tenant, include_resource_instance_roles: false, role: UNSET,
                           search: UNSET, page: 1, per_page: nil)
        pages(Routes::TENANTS_LIST_TENANT_USERS, Models::UserRead, page, per_page,
              keys: { tenant_id: tenant },
              filters: { include_resource_instance_roles:, role:, search: })
      end

      # Removes a user from a tenant, with the roles that the user has in it, also on its resource
      # instances. A user who then has no role or membership in any tenant is deleted from the
      # environment.
      #
      # @param tenant [String] the key or ID of the tenant
      # @param user [String] the key or ID of the user
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the user has neither a role nor a membership in the tenant, unless
      #   an earlier attempt of this call may have removed them
      # @raise [Error] if the call fails
      def remove_user(tenant, user)
        none(Routes::TENANTS_REMOVE_USER, keys: { tenant_id: tenant, user_id: user })
      end

      # Changes a tenant. Fields that the update leaves out stay as they are, and each field that it
      # has replaces the whole old value.
      #
      # @param tenant [String] the key or ID of the tenant
      # @param update [Models::TenantUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::TenantRead] the tenant after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such tenant
      # @raise [Error] if the call fails
      def update(tenant, update = UNSET, **fields)
        one(Routes::TENANTS_UPDATE, Models::TenantRead,
            keys: { tenant_id: tenant }, body: body(Models::TenantUpdate, update, fields, 'update'))
      end
    end
  end
end
