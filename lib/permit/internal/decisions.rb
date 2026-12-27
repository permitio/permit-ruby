# frozen_string_literal: true

require_relative 'service'
require_relative '../check_request'
require_relative '../generated/models'

module Permit
  module Internal
    # The bodies and the replies of {Checks} and of {Services::AuthZen}. Its methods get the values
    # as the caller gave them.
    class Decisions < Service
      # What a header can hold.
      VISIBLE = /\A[!-~]+\z/
      # The attributes and the context that a caller gives.
      OBJECT = Types.map(Types::ANY)
      # The decision of a check. Only true and false are one, and everything else raises.
      ALLOWED = Types.nested('allow', Types::BOOLEAN)

      # A list in a reply with exactly one decision for each question. With another number, nobody
      # knows which decision belongs to which question.
      class Verdicts
        def initialize(field, item, count)
          @list = Types.nested(field, Types.list(item))
          @count = count
        end

        def load(json, at)
          found = @list.load(json, at)
          return found if found.size == @count

          raise Malformed, problem(found.size)
        end

        private

        def problem(found) = "the reply has #{found} decisions for #{@count} questions"
      end

      # The decisions of a bulk check.
      class BulkVerdicts < Verdicts
        def initialize(count) = super('allow', ALLOWED, count)

        private

        def problem(found)
          text = "the reply has #{found} decisions for #{@count} checks. If you run the PDP " \
                 'yourself, check its version and its logs'
          return text unless found.zero?

          "#{text}. A container older than 0.9.0 gives none until its policy is loaded"
        end
      end

      # An entry of a check in all tenants: the tenant if it allows, and else nil. The tenant has to
      # be there in both cases, because without it the entry is no answer.
      module AllowedTenant
        TENANT = Types.nested('tenant', Types.model { Models::TenantDetails })

        def self.load(json, at)
          allowed = ALLOWED.load(json, at)
          tenant = TENANT.load(json, at)
          tenant if allowed
        end
      end

      # The authorized users without those who have no assignment, because nothing allows these.
      module AuthorizedUsers
        def self.load(json, at)
          found = Models::AuthorizedUsers.load(json, at)
          found.with(users: found.users.reject { |_, assignments| assignments.empty? })
        end
      end

      # One page of a search: its results, and the token of the next page or nil.
      class ResultPage
        def initialize(item, tokens)
          @results = Types.nested('results', Types.list(item))
          @tokens = tokens
        end

        def load(json, at)
          page = Types.expect(json, Hash, at)['page']
          [@results.load(json, at), next_token(page, "#{at}.page")]
        end

        private

        def next_token(page, at)
          return if page.nil?

          token = Types.expect(page, Hash, at)['next_token']
          return if token.nil? || token == ''

          token = Types.expect(token, String, "#{at}.next_token")
          return token unless @tokens.include?(token)

          raise Malformed, 'the reply names a next page that it named before'
        end
      end

      # `pdp` is the {Caller} for the PDP.
      def initialize(pdp, config)
        super(pdp)
        @tenant = config.default_tenant
        @context = config.context
      end

      def check(user, action, resource, context)
        resource = Resource.from(resource, 'resource')
        body = question(User.from(user, 'user'), text(action, 'action'), placed(resource),
                        object(context))
        one(Routes::PERMIT_CHECK, ALLOWED, headers: tenant_header(tenant_of(resource)), body: body)
      end

      def bulk_check(checks)
        checks = Types.list(Types.model { CheckRequest }).cast(checks, 'checks')
        bulk(checks.map do |check|
          question(check.user, check.action, placed(check.resource), check.context)
        end)
      end

      def filter_objects(user, action, objects, context)
        user = User.from(user, 'user')
        action = text(action, 'action')
        context = object(context)
        unless objects.is_a?(Array)
          raise ArgumentError, "objects is #{Types.kind(objects)}. Use an Array."
        end

        objects = objects.dup
        allowed = bulk(objects.map.with_index do |object, i|
          resource = Resource.from(yield(object), "the resource of objects[#{i}]")
          question(user, action, placed(resource), context)
        end)
        objects.select.with_index { |_, i| allowed.fetch(i) }
      end

      # The PDP decides for each tenant, and puts it only into the tenant of the resource. So the
      # context of the resource gets no tenant, which would be another one.
      def check_in_all_tenants(user, action, resource, context)
        resource = Resource.from(resource, 'resource').dump
        resource['tenant'] ||= @tenant if @tenant
        body = question(User.from(user, 'user'), text(action, 'action'), resource, object(context))
        type = Types.nested('allowed_tenants', Types.list(AllowedTenant))
        one(Routes::PERMIT_CHECK_IN_ALL_TENANTS, type, body: body).compact.freeze
      end

      def check_url(user, http_method, url, tenant, context)
        tenant = text(tenant, 'tenant')
        body = { 'user' => user_json(user), 'http_method' => text(http_method, 'http_method'),
                 'url' => text(url, 'url'), 'tenant' => tenant }
        one(Routes::PERMIT_CHECK_URL, ALLOWED, headers: tenant_header(tenant),
                                               body: with_context(body, object(context)))
      end

      def user_tenants(user, context)
        type = Types.list(Types.model { Models::TenantDetails })
        one(Routes::PERMIT_GET_USER_TENANTS, type,
            body: with_context({ 'user' => user_json(user) }, object(context)))
      end

      # `filters` has the lists of keys as the caller gave them, or UNSET.
      def user_permissions(user, filters, context)
        body = { 'user' => user_json(user) } #: Hash[String, untyped]
        filters.each do |name, keys|
          next if UNSET.equal?(keys)

          body[name.name] = Types.refuse(texts(keys, name.name), %i[blank empty], name.name)
        end
        one(Routes::PERMIT_GET_USER_PERMISSIONS,
            Types.map(Types.model { Models::ObjectPermissions }),
            body: with_context(body, object(context)))
      end

      def authorized_users(action, resource, context)
        body = { 'action' => text(action, 'action'),
                 'resource' => tidy(placed(Resource.from(resource, 'resource'))) }
        one(Routes::PERMIT_GET_AUTHORIZED_USERS, AuthorizedUsers,
            body: with_context(body, object(context)))
      end

      def local_role_assignments(number, size, filters)
        page(Routes::PERMIT_GET_LOCAL_ROLE_ASSIGNMENTS, Models::LocalRoleAssignment, number, size,
             filters: filters)
      end

      def all_local_role_assignments(number, size, filters)
        pages(Routes::PERMIT_GET_LOCAL_ROLE_ASSIGNMENTS, Models::LocalRoleAssignment, number, size,
              filters: filters)
      end

      def evaluation(evaluation)
        one(Routes::AUTH_ZEN_EVALUATION, AuthZenDecision, body: evaluation_json(evaluation))
      end

      def evaluations(evaluations)
        bodies = Types.list(Types.model { AuthZenEvaluation }).cast(evaluations, 'evaluations')
                      .map { |evaluation| evaluation_json(evaluation) }
        type = Verdicts.new('evaluations', Types.model { AuthZenDecision }, bodies.size)
        some(Routes::AUTH_ZEN_EVALUATIONS, type, bodies, 'evaluations' => bodies)
      end

      # Reads all pages of a search within the time of one call. `item` reads one result.
      def search(route, item, body, context)
        body = with_context(body.transform_values { |part| tidy(part) }, object(context))
        @api.check(Call.new(route: route, body: body))
        deadline = @api.deadline
        found = [] #: Array[untyped]
        tokens = [] #: Array[String]
        loop do
          sent = tokens.empty? ? body : body.merge('page' => { 'next_token' => tokens.last })
          results, token = @api.one(Call.new(route: route, body: sent),
                                    ResultPage.new(item, tokens), deadline: deadline)
          found.concat(results)
          return found.freeze if token.nil?

          tokens << token
        end
      end

      # A text that says something.
      def text(value, name) = Types.refuse(Types.text(value, name), %i[blank], name)

      private

      def object(context) = OBJECT.cast(context, 'context')
      def user_json(user) = tidy(User.from(user, 'user').dump)

      def bulk(bodies)
        some(Routes::PERMIT_BULK_CHECK, BulkVerdicts.new(bodies.size), bodies, bodies)
      end

      # Sends nothing without questions, but says that the client is closed.
      def some(route, type, questions, body)
        call = Call.new(route: route, body: body)
        return @api.one(call, type) unless questions.empty?

        @api.check(call)
        none = [] #: Array[untyped]
        none.freeze
      end

      def question(user, action, resource, context)
        with_context({ 'user' => tidy(user.dump), 'action' => action,
                       'resource' => tidy(resource) }, context)
      end

      def evaluation_json(evaluation)
        with_context({ 'subject' => tidy(evaluation.subject.dump),
                       'action' => { 'name' => evaluation.action },
                       'resource' => tidy(evaluation.resource.dump) }, evaluation.context)
      end

      def tenant_of(resource)
        tenant = resource.tenant || @tenant
        return tenant if tenant

        raise ArgumentError, 'The resource has no tenant, and the client has no default tenant. ' \
                             'Name the tenant of the resource.'
      end

      # The resource with the tenant to decide in. Policies can also read it from the context of the
      # resource.
      def placed(resource)
        tenant = tenant_of(resource)
        { **resource.dump, 'tenant' => tenant,
                           'context' => { 'tenant' => tenant, **resource.context } }
      end

      # The PDP takes no null for an object that is not there, so an empty one is left out.
      def tidy(json) = json.reject { |_, value| value == {} }

      def with_context(body, context)
        merged = merge(@context, context)
        merged.empty? ? body : { **body, 'context' => merged }
      end

      # The names of `ours` and of `own`, which wins, at every depth.
      def merge(ours, own)
        ours.merge(own) do |_, our, other|
          our.is_a?(Hash) && other.is_a?(Hash) ? merge(our, other) : other
        end
      end

      def tenant_header(tenant) = VISIBLE.match?(tenant) ? { 'X-Tenant-ID' => tenant } : {}
    end
  end
end
