# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    # What is behind a {Client}. A view of a client is a core with other settings or another scope,
    # on the same connections.
    class Core
      include Quiet

      attr_reader :config

      # The callers for the Permit API and for the PDP.
      attr_reader :api, :pdp

      # The {Facts} for the services whose calls can go through the PDP.
      attr_reader :facts

      class << self
        # Returns the core of a new client.
        def open(config)
          api = endpoint(config, config.api_url, pdp: false)
          pdp = endpoint(config, config.pdp_url, pdp: true)
          warn(config, api, pdp)
          new(config, [api, pdp], ScopeSource.new(config.scope), Gate.new)
        end

        private

        def endpoint(config, url, pdp:)
          Endpoint.new(url: url, pdp: pdp, connections: Connections.new(url, store: config.store))
        end

        def warn(config, api, pdp)
          if api.in_clear?
            config.log.warn("The API URL #{api.address} uses http, so the API key is sent " \
                            'without encryption.')
          end
          return unless config.facts_via_pdp && pdp.cloud_pdp?

          config.log.warn('Facts go through the PDP, and the cloud PDP does not serve them. Use ' \
                          'the URL of a PDP container.')
        end
      end

      # `scoped`: the scope is another one than that of the client. `view`: another core closes the
      # connections.
      def initialize(config, endpoints, scope, gate, scoped: false, view: false)
        @config = config
        @endpoints = endpoints
        @scope = scope
        @gate = gate
        @scoped = scoped
        @view = view
        api, pdp = endpoints
        @api = Caller.new(config, api, scope, gate, config.api_timeout)
        @pdp = Caller.new(config, pdp, scope, gate, config.pdp_timeout)
        # Facts have the time limit of the API on both ways.
        through_pdp = Caller.new(config, pdp, scope, gate, config.api_timeout)
        @facts = Facts.new(@api, (through_pdp if config.facts_via_pdp), scoped: scoped,
                                                                        wait: config.wait)
      end

      def with_scope(project, environment)
        scope = ScopeSource.new(Config.scope(project, environment))
        Core.new(@config, @endpoints, scope, @gate.view, scoped: true, view: true)
      end

      def with_timeout(seconds)
        seconds = Config.seconds(seconds, 'seconds')
        config = @config.with(api_timeout: seconds, pdp_timeout: seconds)
        Core.new(config, @endpoints, @scope, @gate.view, scoped: @scoped, view: true)
      end

      def close
        @gate.close
        @scope.wake
        @endpoints.each { |endpoint| endpoint.connections.close } unless @view
      end
    end
  end
end
