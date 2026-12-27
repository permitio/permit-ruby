# frozen_string_literal: true

require_relative 'internal/decisions'

module Permit
  # The permission checks of a {Client}, and the scope of its API key.
  #
  # The PDP makes the decisions. A check returns a decision only if the PDP made one: a failure
  # raises an {Error}, and never looks like a "no".
  #
  # A user is a key, or a {User} or a Hash with its fields. A resource is a text such as `document`
  # or `document:report-7`, or a {Resource} or a Hash with its fields. An unknown name in a Hash
  # raises, and so does a key that is `nil`.
  #
  #     permit.check('jane', 'read', 'document:report-7')
  #     permit.check({ key: 'jane', attributes: { department: 'finance' } }, 'read',
  #                  { type: 'document', key: 'report-7', tenant: 'acme' })
  #
  # A resource without a tenant is checked in the default tenant of the client.
  module Checks
    # Returns whether a user may do an action on a resource.
    #
    #     head :forbidden unless permit.check(user.id.to_s, 'read', 'document:report-7')
    #
    # The cloud PDP does not evaluate attribute-based rules, and does not say so.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param action [String] the key of the action
    # @param resource [String, Resource, Hash] the object or the resource type
    # @param context [Hash] what your own policy code can read, merged with the context of the
    #   client. The conditions of user sets and resource sets cannot read it: for a condition, send
    #   the value as an attribute of the user or the resource.
    # @return [Boolean] true if the PDP allows it, and false if it denies it. Every failure raises.
    # @raise [UnexpectedResponseError] if the reply is not a decision
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid, or the resource has no tenant and the
    #   client has no default tenant
    def check(user, action, resource, context: {})
      decisions.check(user, action, resource, context)
    end

    # Makes several checks with one request.
    #
    #     permit.bulk_check([{ user: 'jane', action: 'read', resource: 'document:a' },
    #                        { user: 'jane', action: 'edit', resource: 'document:a' }])
    #
    # The PDP limits the size of a request and the time for it. If a list is too long, the call
    # fails and returns no decision, so split a long list into several calls.
    #
    # @param checks [Array<CheckRequest, Hash>] the checks. Without any, the call sends nothing.
    # @return [Array<Boolean>] one decision for each check, in the same order
    # @raise [UnexpectedResponseError] if the reply does not have one decision for each check
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if a check is not valid, or its resource has no tenant and the client
    #   has no default tenant
    def bulk_check(checks) = decisions.bulk_check(checks)

    # Returns the objects that a user may do an action on, in the same order. It makes one
    # {#bulk_check}.
    #
    #     permit.filter_objects('jane', 'read', reports) do |report|
    #       { type: 'report', key: report.id.to_s, tenant: report.account_key }
    #     end
    #
    # The PDP limits the size of a request and the time for it. If a list is too long, the call
    # fails and returns no object, so split a long list into several calls.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param action [String] the key of the action
    # @param objects [Array] the objects. Without any, the call sends nothing.
    # @param context [Hash] what your own policy code can read, merged with the context of the
    #   client. The conditions of user sets and resource sets cannot read it.
    # @yield the resource of an object. Without a block, the objects are the resources.
    # @yieldparam object [Object] one of the objects
    # @yieldreturn [String, Resource, Hash] the resource that stands for this object
    # @return [Array] the objects that the PDP allows
    # @raise [UnexpectedResponseError] if the reply does not have one decision for each object
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid, or a resource has no tenant and the
    #   client has no default tenant
    def filter_objects(user, action, objects, context: {}, &resource_of)
      resource_of ||= ->(object) { object }
      decisions.filter_objects(user, action, objects, context, &resource_of)
    end

    # Returns the tenants in which a user may do an action on a resource. The PDP decides for each
    # tenant, so the tenant of the resource does not matter. The list can have a tenant that the
    # object is not in, because the PDP does not compare it with that of the stored object.
    #
    # Only the PDP container serves this call. The cloud PDP answers with status 404.
    # {#get_user_permissions} works with both.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param action [String] the key of the action
    # @param resource [String, Resource, Hash] the object or the resource type
    # @param context [Hash] what your own policy code can read, merged with the context of the
    #   client. The conditions of user sets and resource sets cannot read it.
    # @return [Array<Models::TenantDetails>] the tenants that allow it, or an empty list
    # @raise [UnexpectedResponseError] if the reply is not a list of decisions
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid
    def check_in_all_tenants(user, action, resource, context: {})
      decisions.check_in_all_tenants(user, action, resource, context)
    end

    # Returns whether a user may send an HTTP request to a URL. The URL mapping rules of the
    # environment decide which action and resource that is. The PDP denies a URL without a rule.
    #
    #     permit.check_url('jane', 'GET', 'https://app.example.com/reports', tenant: 'acme')
    #
    # Only the PDP container serves this call. The cloud PDP answers with status 404.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param http_method [String] the HTTP method, such as `GET`
    # @param url [String] the URL that the user asks for, such as
    #   `https://app.example.com/reports`
    # @param tenant [String] the key of the tenant. The default tenant is not used here.
    # @param context [Hash] what your own policy code can read, merged with the context of the
    #   client. The conditions of user sets and resource sets cannot read it.
    # @return [Boolean] true if the PDP allows it, and false if it denies it. Every failure raises.
    # @raise [UnexpectedResponseError] if the reply is not a decision
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid
    def check_url(user, http_method, url, tenant:, context: {})
      decisions.check_url(user, http_method, url, tenant, context)
    end

    # Returns the tenants in which a user has a role. The PDP leaves out a tenant in which the user
    # is a member without a role, and does not count roles on single objects.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param context [Hash] sent to the PDP, merged with the context of the client. Your own policy
    #   code cannot read it here.
    # @return [Array<Models::TenantDetails>] the tenants, or an empty list
    # @raise [UnexpectedResponseError] if the reply is not a list of tenants
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid
    def get_user_tenants(user, context: {}) = decisions.user_tenants(user, context)

    # Returns the permissions and roles of a user.
    #
    #     found = permit.get_user_permissions('jane', resource_types: ['document'])
    #     found['document:report-7']&.permissions   # => ["document:read"]
    #
    # The PDP container includes what attribute-based rules allow only if the context has
    # `enable_abac_user_permissions` set to true, and only for the types in `resource_types`. Name
    # `__tenant` there too, to keep what the roles in tenants allow. The cloud PDP never includes
    # what attribute-based rules allow.
    #
    # Your own policy code cannot read the context here. If it makes an attribute from the context,
    # a rule on that attribute can decide otherwise than in {#check}.
    #
    # @param user [String, User, Hash] the key of the user, or a user with attributes
    # @param tenants [Array<String>] only the permissions in these tenants. This narrows the result,
    #   and is not a permission check: compare the key of the tenant before you use an entry for it.
    # @param resources [Array<String>] only the permissions on these objects, such as
    #   `document:budget`
    # @param resource_types [Array<String>] only the permissions on objects of these types
    # @param context [Hash] settings for the PDP, such as `enable_abac_user_permissions`, merged
    #   with the context of the client
    # @return [Hash{String => Models::ObjectPermissions}] the permissions by object: `__tenant:acme`
    #   for a tenant, and `document:budget` for an object. It is empty if none is found.
    # @raise [UnexpectedResponseError] if the reply is not a map of permissions
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid. An empty Array is refused. Leave the
    #   argument out to get everything.
    def get_user_permissions(user, tenants: UNSET, resources: UNSET, resource_types: UNSET,
                             context: {})
      filters = { tenants: tenants, resources: resources, resource_types: resource_types }
      decisions.user_permissions(user, filters, context)
    end

    # Returns the users who may do an action on a resource.
    #
    # The PDP container includes a user whom only an attribute-based rule allows if the context has
    # `enable_abac_authorized_users` set to true. The cloud PDP never includes such a user.
    #
    # Your own policy code cannot read the context here. If it makes an attribute from the context,
    # a rule on that attribute can decide otherwise than in {#check}.
    #
    # @param action [String] the key of the action
    # @param resource [String, Resource, Hash] the object or the resource type
    # @param context [Hash] settings for the PDP, such as `enable_abac_authorized_users`, merged
    #   with the context of the client
    # @return [Models::AuthorizedUsers] the users, and what allows each of them
    # @raise [UnexpectedResponseError] if the reply is not a map of users
    # @raise [Error] if the call fails in another way
    # @raise [ArgumentError] if an argument is not valid, or the resource has no tenant and the
    #   client has no default tenant
    def get_authorized_users(action, resource, context: {})
      decisions.authorized_users(action, resource, context)
    end

    # Returns one page of the role assignments that the PDP container holds. They are not a
    # decision: use {#check} to allow something.
    #
    # Only the PDP container serves this call. The cloud PDP answers with status 404.
    #
    # @param user [String] only the role assignments of this user
    # @param role [String] only the assignments of this role
    # @param tenant [String] only the role assignments in this tenant
    # @param resource [String] only the role assignments on objects of this resource type
    # @param resource_instance [String] only the role assignments on this object, such as
    #   `document:budget`
    # @param page [Integer] the number of the page, from 1
    # @param per_page [Integer, nil] how many items a page has: up to 100, and 30 by default
    # @return [Page<Models::LocalRoleAssignment>] the page. The container does not say how many role
    #   assignments there are.
    # @raise [ArgumentError] if an argument is not valid. `nil` and a blank key are refused,
    #   because they would list the role assignments of everybody.
    # @raise [Error] if the call fails
    def get_local_role_assignments(user: UNSET, role: UNSET, tenant: UNSET, resource: UNSET,
                                   resource_instance: UNSET, page: 1, per_page: nil)
      filters = { user: user, role: role, tenant: tenant, resource: resource,
                  resource_instance: resource_instance }
      decisions.local_role_assignments(page, per_page, filters)
    end

    # Returns all role assignments that the PDP container holds, from {#get_local_role_assignments}.
    # They come one page at a time, while you read them.
    #
    # @param user [String] only the role assignments of this user
    # @param role [String] only the assignments of this role
    # @param tenant [String] only the role assignments in this tenant
    # @param resource [String] only the role assignments on objects of this resource type
    # @param resource_instance [String] only the role assignments on this object, such as
    #   `document:budget`
    # @param page [Integer] the number of the first page, from 1
    # @param per_page [Integer, nil] how many items one request asks for: up to 100, which is also
    #   the default
    # @return [Pages<Models::LocalRoleAssignment>]
    # @raise [ArgumentError] if an argument is not valid. `nil` and a blank key are refused,
    #   because they would list the role assignments of everybody.
    # @raise [Error] if the call fails
    def get_all_local_role_assignments(user: UNSET, role: UNSET, tenant: UNSET, resource: UNSET,
                                       resource_instance: UNSET, page: 1, per_page: nil)
      filters = { user: user, role: role, tenant: tenant, resource: resource,
                  resource_instance: resource_instance }
      decisions.all_local_role_assignments(page, per_page, filters)
    end

    # Returns the project and the environment that calls to the Permit API act on. Without a scope
    # in the settings of the client, they are those of the API key, which the first call that needs
    # them looks up and the client then keeps. Call this at startup to check the key.
    #
    # With a scope in the settings, the call sends nothing.
    #
    # @return [Scope]
    # @raise [Error] if the call fails
    def get_scope = @core.api.own_scope

    private

    def decisions = Internal::Decisions.new(@core.pdp, @core.config)
  end
end
