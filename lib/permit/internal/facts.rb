# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    Wait = Data.define(:seconds, :policy, :demanded)

    # How long the PDP container waits for a change, and what it does after that. `demanded`: the
    # application asked for the wait on a service, and not in the settings of the client.
    class Wait
      def self.of(seconds, policy, name:, demanded: false)
        policy = policy.name if policy.is_a?(Symbol)
        unless [nil, 'ignore', 'fail'].include?(policy)
          raise ArgumentError, 'The sync policy is neither :ignore nor :fail.'
        end

        new(seconds: Config.seconds(seconds, name, zero: true), policy: policy, demanded: demanded)
      end

      def headers
        { 'X-Wait-Timeout' => Filters.seconds(seconds), 'X-Timeout-Policy' => policy }.compact
      end
    end

    # The calls of the services whose facts can go through the PDP container. It has the methods of
    # a {Caller}, and picks the server.
    class Facts
      include Quiet

      # The caller for the API, whatever the settings say.
      attr_reader :api

      # `pdp` is nil if the facts go to the API. `scoped`: the client comes from `with_scope`.
      def initialize(api, pdp, scoped: false, wait: nil)
        @api = api
        @pdp = pdp
        @scoped = scoped
        @wait = wait
      end

      def one(call, type) = target.one(turned(call), type)
      def with_status(call, type) = target.with_status(turned(call), type)
      def none(call) = target.none(turned(call))
      def page(call, item, number, size) = target.page(turned(call), item, number, size)
      def check(call) = target.check(turned(call))

      # A copy whose calls wait for the PDP. A call that cannot wait raises.
      def waiting(seconds, policy)
        if @pdp.nil?
          raise StateError, 'Only the PDP container waits for the sync. Create the client with ' \
                            'facts_via_pdp: true.'
        end

        wait = Wait.of(seconds, policy || @wait&.policy, name: 'seconds', demanded: true)
        Facts.new(@api, @pdp, scoped: @scoped, wait: wait)
      end

      private

      def target = @pdp || @api

      # The same call for the PDP container, if the facts go through it.
      def turned(call)
        return call if @pdp.nil?

        route = call.route
        refuse(route)
        call = call.with(route: route.with(path: route.container, server: :pdp,
                                           container_only: true))
        wait = @wait
        return call unless wait && route.waits

        call.with(headers: call.headers.merge(wait.headers),
                  extra_time: call.extra_time + wait.seconds)
      end

      def refuse(route)
        if @scoped
          raise StateError, "#{route.operation} cannot use the scope of with_scope, because " \
                            'facts go through the PDP, which acts on the environment of its own ' \
                            'API key. Use a client without facts_via_pdp for another scope.'
        elsif @wait&.demanded && !route.waits
          raise StateError, "The PDP does not wait for #{route.operation}. Call it on the " \
                            'service without wait_for_sync.'
        end
      end
    end

    # For the services whose calls can wait until the PDP container has the change. They have the
    # documentation of the method.
    module WaitsForSync
      def wait_for_sync(seconds, policy: nil)
        self.class.new(@api.waiting(seconds, policy)) #: instance
      end
    end
  end
end
