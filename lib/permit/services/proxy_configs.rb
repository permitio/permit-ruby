# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The proxy configs of an environment. A proxy config has the credential that the Permit proxy
    # adds to the requests it sends on to a backend service, and the rules that map a request to a
    # resource and an action.
    #
    # The credential is a {ProxyConfigSecret}, which does not print. {ProxyConfigSecret#reveal}
    # returns it. If the API key of the client cannot change proxy configs, the API gives the text
    # `********` in place of the credential.
    class ProxyConfigs < Internal::Service
      # What stands in front of the credential in many headers. The rest is a credential too.
      SCHEME = /\A\s*(?:bearer|basic|token)\s+/i
      private_constant :SCHEME

      # Creates a proxy config. The secret also gives it the auth mechanism. For a proxy config
      # without a credential, set both to nil.
      #
      #     permit.proxy_configs.create(
      #       key: 'reports', name: 'Reports', secret: Permit::ProxyConfigSecret.bearer(token),
      #       mapping_rules: [{ http_method: 'get', url: 'https://reports.example.com/documents',
      #                         resource: 'document', action: 'read' }]
      #     )
      #
      # The API also creates the resources, actions and attributes that the mapping rules name and
      # the environment does not have. {#update} does not.
      #
      # @param proxy_config [Models::ProxyConfigCreate, Hash] the proxy config to create
      # @param fields the same as keywords, in place of `proxy_config`
      # @return [Models::ProxyConfigRead] the new proxy config
      # @raise [ArgumentError] if an argument is not valid, or the secret is a text with a colon
      #   that was read from a proxy config, and there is no `auth_mechanism`. Nothing is sent then.
      # @raise [ConflictError] if there is a proxy config with the key
      # @raise [ForbiddenError] if the API key may not do this, or a policy guard protects the
      #   environment
      # @raise [ValidationError] if the API does not accept a value
      # @raise [Error] if the call fails
      def create(proxy_config = UNSET, **fields)
        config = made(Models::ProxyConfigCreate, proxy_config, fields, 'proxy_config')
        refuse_unclear(config)
        save(Routes::PROXY_CONFIGS_CREATE, config)
      end

      # Deletes a proxy config.
      #
      # @param proxy_config [String] the key or ID of the proxy config
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such proxy config, unless an earlier attempt of this
      #   call may have deleted it
      # @raise [ForbiddenError] if the API key may not do this, or a policy guard protects the
      #   environment
      # @raise [Error] if the call fails
      def delete(proxy_config)
        none(Routes::PROXY_CONFIGS_DELETE, keys: { proxy_config_id: proxy_config })
      end

      # Reads a proxy config.
      #
      # @param proxy_config [String] the key or ID of the proxy config
      # @return [Models::ProxyConfigRead] the proxy config
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such proxy config
      # @raise [Error] if the call fails
      def get(proxy_config)
        one(Routes::PROXY_CONFIGS_GET, Models::ProxyConfigRead,
            keys: { proxy_config_id: proxy_config })
      end

      # Reads one page of the proxy configs.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ProxyConfigRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(page: 1, per_page: nil)
        page(Routes::PROXY_CONFIGS_LIST, Models::ProxyConfigRead, page, per_page)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ProxyConfigRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(page: 1, per_page: nil)
        pages(Routes::PROXY_CONFIGS_LIST, Models::ProxyConfigRead, page, per_page)
      end

      # Changes a proxy config. Fields that the update leaves out stay as they are. A new secret
      # also changes the auth mechanism to its own. To remove the credential, set both to nil.
      #
      # A mapping rule replaces the rule with the same URL and HTTP method, or is added if there is
      # none. A rule with `should_delete` removes that rule. The proxy config keeps its other rules.
      # If it has several rules with the same URL and HTTP method, such as for different headers, an
      # update with any mapping rule keeps only the last of them.
      #
      # @param proxy_config [String] the key or ID of the proxy config
      # @param update [Models::ProxyConfigUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ProxyConfigRead] the proxy config after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such proxy config
      # @raise [ForbiddenError] if the API key may not do this, or a policy guard protects the
      #   environment
      # @raise [ValidationError] if the API does not accept a value
      # @raise [Error] if the call fails
      def update(proxy_config, update = UNSET, **fields)
        save(Routes::PROXY_CONFIGS_UPDATE,
             made(Models::ProxyConfigUpdate, update, fields, 'update'),
             keys: { proxy_config_id: proxy_config })
      end

      private

      def save(route, config, **parts)
        body = with_mechanism(config).dump
        headers = (config.mapping_rules || []).flat_map { |rule| (rule.headers || {}).values }
        one(route, Models::ProxyConfigRead,
            body: body, secrets: with_bare(credentials(body['secret'])),
            possible_secrets: with_bare(headers), **parts)
      end

      # Without an auth mechanism, the API takes any text for a bearer token.
      def refuse_unclear(config)
        secret = config.secret
        return if secret.nil? || secret.mechanism || config.key?(:auth_mechanism)

        text = secret.reveal
        return unless text.is_a?(String) && text.include?(':')

        raise ArgumentError, 'The secret was read from a proxy config, and can be a bearer token ' \
                             'or a user name and password. Also set the auth_mechanism of that ' \
                             'proxy config.'
      end

      # The API can know more mechanisms than this version, so such a one is sent as it is.
      def with_mechanism(config)
        needed = config.secret&.mechanism
        return config unless needed
        return config.with(auth_mechanism: needed) unless config.key?(:auth_mechanism)

        given = config.auth_mechanism
        others = Models::AuthMechanism::ALL - [needed]
        return config unless given.nil? || others.include?(given)

        raise ArgumentError, "auth_mechanism is not #{needed}, which the secret needs. Leave " \
                             'it out.'
      end

      # What a reply could repeat: the credential, the password alone, and the header of both.
      def credentials(secret)
        case secret
        when Hash then secret.values
        when /:/ then [secret, secret.split(':', 2).last, [secret].pack('m0')]
        when String then [secret]
        else []
        end
      end

      # The values, and those with a scheme also without it.
      def with_bare(values) = values + values.grep(SCHEME).map { |text| text.sub(SCHEME, '').strip }
    end
  end
end
