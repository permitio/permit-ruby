# frozen_string_literal: true

require_relative 'checks'
require_relative 'services'

module Permit
  # A client for the Permit API and a PDP.
  #
  # Make one client when the application starts, and use it for all requests. Threads can share it,
  # and it also works in a process that was made with `fork`.
  #
  #     permit = Permit::Client.new(api_key: ENV.fetch('PERMIT_API_KEY'),
  #                                 pdp_url: 'http://pdp:7766')
  #     permit.users.sync(key: 'jane', email: 'jane@example.com')
  #
  # The permission checks are methods of the client itself, see {Checks}. The rest of the API is in
  # {Services}, one for each kind of object, such as {#users}.
  class Client
    include Checks

    # Checks all settings, and sends nothing.
    #
    # The API key and the two URLs come from the environment variables `PERMIT_API_KEY`,
    # `PERMIT_API_URL` and `PERMIT_PDP_URL` if they are not given. An empty variable counts as not
    # set.
    #
    # @param api_key [String] the API key of an environment, a project or an organization
    # @param api_url [String] the URL of the Permit API, by default `https://api.permit.io`
    # @param pdp_url [String] the URL of the PDP, by default `http://localhost:7766`
    # @param project [String, nil] the project that the calls act on. By default it is that of the
    #   API key, which the client asks the API for when it needs it first.
    # @param environment [String, nil] the environment that the calls act on. It needs `project`.
    # @param timeout [Numeric] the most seconds for a whole call, with its repeats and waits
    # @param api_timeout [Numeric, nil] the same only for calls to the API
    # @param pdp_timeout [Numeric, nil] the same only for calls to the PDP
    # @param max_retries [Integer] how often a call that failed is sent again at most. 0 turns
    #   repeats off.
    # @param max_backoff [Numeric] the most seconds between two attempts, if the server does not ask
    #   for another time
    # @param default_tenant [String, nil] the tenant of a check that names none. With nil, such a
    #   check raises.
    # @param context [Hash] what the client adds to the context of every check
    # @param facts_via_pdp [Boolean] whether the calls about users, tenants, role assignments,
    #   resource instances and relationship tuples go through the PDP. Only the PDP container
    #   serves them. Before its version 0.9.17, it uses only the last value of a filter with
    #   several values, and gives no error. A call that names an object by its key, such as
    #   {Services::Users#get}, then also refuses a key that holds a backslash, `?`, `#` or an escape
    #   such as `%20`, or that ends with `;`.
    # @param wait_for_sync [Numeric, nil] the most seconds that such a call waits until the PDP has
    #   the change. It needs `facts_via_pdp: true`. With nil, the container has its own limit, by
    #   default 10 seconds. Keep it well below 60 seconds: by default, the container then ends the
    #   call with status 502, also if Permit made the change.
    # @param sync_policy [Symbol, String, nil] what happens if the PDP does not have the change by
    #   then: `:ignore` answers as if it had, and `:fail` raises. It needs `wait_for_sync`.
    # @param ca_file [String, nil] the path of a PEM file with the certificates to trust, for the
    #   API and the PDP. It takes the place of the certificates of the system.
    # @param logger [Logger, nil] gets a line for each request at the level `debug`, and warnings
    #   about the settings. The lines have no keys, no bodies and no credentials.
    # @raise [ArgumentError] if a setting is not valid, or there is no API key
    def initialize(api_key: UNSET, api_url: UNSET, pdp_url: UNSET, project: nil, environment: nil,
                   timeout: 30, api_timeout: nil, pdp_timeout: nil, max_retries: 3, max_backoff: 5,
                   default_tenant: 'default', context: {}, facts_via_pdp: false, wait_for_sync: nil,
                   sync_policy: nil, ca_file: nil, logger: nil)
      config = Internal::Config.make(
        api_key: api_key, api_url: api_url, pdp_url: pdp_url, project: project,
        environment: environment, timeout: timeout, api_timeout: api_timeout,
        pdp_timeout: pdp_timeout, max_retries: max_retries, max_backoff: max_backoff,
        default_tenant: default_tenant, context: context, facts_via_pdp: facts_via_pdp,
        wait_for_sync: wait_for_sync, sync_policy: sync_policy, ca_file: ca_file, logger: logger
      )
      @core = Internal::Core.open(config)
    end

    # Returns a client whose calls to the API act on another project and environment. It has the
    # connections and the settings of this one.
    #
    # It sends nothing, so it does not check that the API key can reach them. The PDP decides with
    # the data of the environment of its own API key, whatever the scope is. So with
    # `facts_via_pdp: true`, the calls that go through the PDP raise a {StateError}.
    #
    # @param project [String] the key or the ID of the project
    # @param environment [String, nil] the key or the ID of the environment. Leave it out for calls
    #   that act on a project.
    # @return [Client]
    # @raise [ArgumentError] if a key is not valid
    # @raise [StateError] if this client is closed
    def with_scope(project, environment = nil) = view(@core.with_scope(project, environment))

    # Returns a client with another time limit for each call. It has the connections and the other
    # settings of this one.
    #
    #     permit.with_timeout(0.5).check('jane', 'read', 'document')
    #
    # @param seconds [Numeric] the most seconds for a whole call, with its repeats and waits
    # @return [Client]
    # @raise [ArgumentError] if it is not above 0
    # @raise [StateError] if this client is closed
    def with_timeout(seconds) = view(@core.with_timeout(seconds))

    # Closes the client. Later calls raise a {StateError}.
    #
    # A request that is on its way still gets its reply. A call that waits for its next attempt, or
    # for another call that asks for the scope of the API key, ends at once with a
    # {ConnectionError}. A second call of `close` does nothing.
    #
    # Closing the client from `Permit::Client.new` also ends all clients that came from it with
    # {#with_scope} and {#with_timeout}. Closing one of these ends only that one, and not the
    # clients that were made from it.
    #
    # @return [nil]
    def close
      @core.close
      nil
    end

    # The requests of users for access.
    # @return [Services::AccessRequests]
    def access_requests = Services::AccessRequests.new(@core.api)

    # The API keys of the organization.
    # @return [Services::ApiKeys]
    def api_keys = Services::ApiKeys.new(@core.api)

    # The audit logs of an environment, which record the decisions of its PDPs.
    # @return [Services::AuditLogs]
    def audit_logs = Services::AuditLogs.new(@core.api)

    # The AuthZEN Authorization API of the PDP, for an application that already uses its terms.
    # @return [Services::AuthZen]
    def auth_zen = Services::AuthZen.new(@core.pdp, @core.config)

    # The condition set rules of an environment.
    # @return [Services::ConditionSetRules]
    def condition_set_rules = Services::ConditionSetRules.new(@core.api)

    # The condition sets of an environment.
    # @return [Services::ConditionSets]
    def condition_sets = Services::ConditionSets.new(@core.api)

    # Permit Elements, the embedded user interfaces.
    # @return [Services::Elements]
    def elements = Services::Elements.new(@core.api)

    # The configurations of Permit Elements.
    # @return [Services::ElementsConfigs]
    def elements_configs = Services::ElementsConfigs.new(@core.api)

    # The environments of a project.
    # @return [Services::Environments]
    def environments = Services::Environments.new(@core.api)

    # The groups of an environment.
    # @return [Services::Groups]
    def groups = Services::Groups.new(@core.api)

    # The configurations of the PDPs of an environment.
    # @return [Services::Pdps]
    def pdps = Services::Pdps.new(@core.api)

    # Policy guards, which set permissions for several projects at once and lock them there.
    # @return [Services::PolicyGuards]
    def policy_guards = Services::PolicyGuards.new(@core.api)

    # The projects of the organization that the API key belongs to.
    # @return [Services::Projects]
    def projects = Services::Projects.new(@core.api)

    # The proxy configs of an environment.
    # @return [Services::ProxyConfigs]
    def proxy_configs = Services::ProxyConfigs.new(@core.api)

    # The relationship tuples of an environment.
    # @return [Services::RelationshipTuples]
    def relationship_tuples = Services::RelationshipTuples.new(@core.facts)

    # The action groups of a resource, each of which names several of its actions.
    # @return [Services::ResourceActionGroups]
    def resource_action_groups = Services::ResourceActionGroups.new(@core.api)

    # The actions of a resource, such as `read`.
    # @return [Services::ResourceActions]
    def resource_actions = Services::ResourceActions.new(@core.api)

    # The attributes that instances of a resource can have, with the type of each one.
    # @return [Services::ResourceAttributes]
    def resource_attributes = Services::ResourceAttributes.new(@core.api)

    # The resource instances of an environment, which are the objects to protect, such as one
    # document in a tenant.
    # @return [Services::ResourceInstances]
    def resource_instances = Services::ResourceInstances.new(@core.facts)

    # The relations of a resource to other resources, such as a folder that is the parent of a
    # document.
    # @return [Services::ResourceRelations]
    def resource_relations = Services::ResourceRelations.new(@core.api)

    # The roles of a resource, and their derivations.
    # @return [Services::ResourceRoles]
    def resource_roles = Services::ResourceRoles.new(@core.api)

    # The resources of an environment.
    # @return [Services::Resources]
    def resources = Services::Resources.new(@core.api)

    # The role assignments of an environment.
    # @return [Services::RoleAssignments]
    def role_assignments = Services::RoleAssignments.new(@core.facts)

    # The tenant roles of an environment.
    # @return [Services::Roles]
    def roles = Services::Roles.new(@core.api)

    # The tenants of an environment, and the users that belong to them.
    # @return [Services::Tenants]
    def tenants = Services::Tenants.new(@core.facts)

    # The attributes that users can have, with the type of each one.
    # @return [Services::UserAttributes]
    def user_attributes = Services::UserAttributes.new(@core.api)

    # The invites for people to become users with a role in a tenant.
    # @return [Services::UserInvites]
    def user_invites = Services::UserInvites.new(@core.api)

    # The users of an environment, and their roles.
    # @return [Services::Users]
    def users = Services::Users.new(@core.facts)

    # @return [String] the two URLs, without the API key
    def inspect
      config = @core.config
      "#<Permit::Client api_url=#{config.api_url.to_s.inspect} " \
        "pdp_url=#{config.pdp_url.to_s.inspect}>"
    end
    alias to_s inspect

    # @api private
    def pretty_print(printer) = printer.text(inspect)

    protected

    attr_writer :core

    private

    def view(core) = dup.tap { |copy| copy.core = core }
  end
end
