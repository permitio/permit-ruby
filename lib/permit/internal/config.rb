# frozen_string_literal: true

require 'openssl'
require 'uri'
require_relative 'quiet'

module Permit
  module Internal
    Config = Data.define(:api_key, :api_url, :pdp_url, :scope, :api_timeout, :pdp_timeout,
                         :max_retries, :max_backoff, :default_tenant, :context, :facts_via_pdp,
                         :wait, :store, :log) { include Quiet }

    # The checked settings of a client. `scope` is nil if the API key says it, `wait` if nothing
    # waits for the PDP, and `store`, which has the certificates to trust, if it is that of the
    # system.
    class Config
      API_URL = 'https://api.permit.io'
      PDP_URL = 'http://localhost:7766'
      # The longest time limit, in seconds.
      YEAR = 365.0 * 24 * 3600
      LOGGER = %i[debug? debug warn].freeze

      class << self
        # Takes the keywords of `Client.new`, and checks them. No message quotes a key or a URL,
        # because a URL can hold a password.
        def make(env: ENV, **settings)
          # Each method takes the settings that it knows.
          # steep:ignore:start
          new(**servers(env, **settings), **times(**settings), **facts(**settings),
              **others(**settings))
          # steep:ignore:end
        end

        def scope(project, environment)
          project = Url.key(project, 'project', container: true)
          environment = Url.key(environment, 'environment', container: true) if environment
          Scope.new(project: project, environment: environment)
        end

        # A number of seconds as a Float. More than a year counts as a year.
        def seconds(value, name, zero: false)
          number = value.to_f if real?(value)
          return [number, YEAR].min if number&.positive? || (zero && number&.zero?)

          shown = value.is_a?(Numeric) ? value : Types.kind(value)
          raise ArgumentError, "#{name} is #{shown}. Use a number of seconds " \
                               "#{zero ? 'from' : 'above'} 0."
        end

        private

        def real?(value) = value.is_a?(Numeric) && value.real?

        def servers(env, api_key:, api_url:, pdp_url:, **)
          { api_key: given(api_key, 'api_key', env) { |text, name| key(text, name) },
            api_url: given(api_url, 'api_url', env) { |text, name| url(text || API_URL, name) },
            pdp_url: given(pdp_url, 'pdp_url', env) { |text, name| url(text || PDP_URL, name) } }
        end

        # Yields the text of a setting, and the name of the place that it comes from. The text is
        # nil if the setting is neither in the code nor in the environment.
        def given(value, name, env)
          unless UNSET.equal?(value)
            return yield Types.refuse(Types.text(value, name), [:blank], name), name
          end

          variable = "PERMIT_#{name.upcase}"
          text = env[variable]
          text.nil? || text.empty? ? yield(nil, name) : yield(Types.text(text, variable), variable)
        end

        def key(text, name)
          if text.nil?
            raise ArgumentError, 'There is no API key. Pass api_key, or set PERMIT_API_KEY.'
          elsif !text.match?(/\A[!-~]+\z/)
            raise ArgumentError, "#{name} holds a space, a line break or another character that " \
                                 'an API key does not have.'
          end

          Secret.new(text)
        end

        def url(text, name)
          url = URI.parse(text.sub(%r{/+\z}, ''))
          problem = problem(url)
          raise ArgumentError, "#{name} #{problem}." if problem

          url.freeze
        rescue URI::Error
          raise ArgumentError, "#{name} is not a valid URL. Check it for spaces and line breaks.",
                cause: nil
        end

        def problem(url)
          if !url.is_a?(URI::HTTP)
            'must start with http:// or https://'
          elsif url.hostname.to_s.empty? || !url.port.to_i.between?(1, 65_535)
            'needs a valid host and port'
          elsif url.userinfo
            'must not hold a user name or password'
          elsif url.query || url.fragment
            'must not hold a query or a fragment'
          elsif url.path.to_s.split('/').drop(1).intersect?(['', '.', '..'])
            'must not hold an empty or dot segment in its path'
          end
        end

        def times(timeout:, api_timeout:, pdp_timeout:, **)
          timeout = seconds(timeout, 'timeout')
          { api_timeout: api_timeout.nil? ? timeout : seconds(api_timeout, 'api_timeout'),
            pdp_timeout: pdp_timeout.nil? ? timeout : seconds(pdp_timeout, 'pdp_timeout') }
        end

        def facts(facts_via_pdp:, wait_for_sync:, sync_policy:, **)
          Types::BOOLEAN.cast(facts_via_pdp, 'facts_via_pdp')
          if wait_for_sync.nil?
            raise ArgumentError, 'sync_policy needs wait_for_sync.' unless sync_policy.nil?
          elsif !facts_via_pdp
            raise ArgumentError, 'wait_for_sync needs facts_via_pdp: true.'
          else
            wait = Wait.of(wait_for_sync, sync_policy, name: 'wait_for_sync')
          end

          { facts_via_pdp: facts_via_pdp, wait: wait }
        end

        def others(project:, environment:, max_retries:, max_backoff:, default_tenant:, context:,
                   ca_file:, logger:, **)
          raise ArgumentError, 'environment needs project.' if environment && project.nil?

          { scope: project.nil? ? nil : scope(project, environment),
            max_retries: retries(max_retries),
            max_backoff: seconds(max_backoff, 'max_backoff', zero: true),
            default_tenant: tenant(default_tenant),
            context: Types.map(Types::ANY).cast(context, 'context'),
            store: store(ca_file), log: log(logger) }
        end

        def retries(value)
          return value if value.is_a?(Integer) && !value.negative?

          shown = value.is_a?(Integer) ? value : Types.kind(value)
          raise ArgumentError, "max_retries is #{shown}. Use an Integer from 0."
        end

        def tenant(value)
          return if value.nil?

          Types.refuse(Types.text(value, 'default_tenant'), [:blank], 'default_tenant')
        end

        def store(ca_file)
          return if ca_file.nil?

          path = File.path(ca_file)
          OpenSSL::X509::Store.new.tap do |store|
            store.set_default_paths
            store.add_file(path)
          end
        rescue TypeError, ArgumentError, OpenSSL::X509::StoreError
          raise ArgumentError, 'ca_file is not the path of a readable PEM file with certificates.',
                cause: nil
        end

        def log(logger)
          missing = LOGGER.reject { |name| logger.nil? || logger.respond_to?(name) }
          raise ArgumentError, "logger has no method #{missing.first}." if missing.any?

          Log.new(logger)
        end
      end
    end
  end
end
