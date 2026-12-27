# frozen_string_literal: true

module Permit
  module Internal
    # What the spec says about the request of one operation.
    #
    # `operation` is its name in an error. `server` is `:api` or `:pdp`. `resend` is `:if_failed`,
    # `:if_refused`, `:if_failed_or_conflict` or `:never`, and `except` has another rule for a value
    # in the body: `{ 'role' => ['a_role', :if_refused] }`. `container` is the path on the PDP
    # container for a call that can go through it. `container_only`: the cloud PDP does not serve
    # it. `waits`: the container can wait until the change arrived. `filters` has a {Param} for each
    # filter.
    Route = Data.define(:operation, :http_method, :path, :server, :resend, :except, :container,
                        :container_only, :waits, :max_per_page, :filters) do
      def self.of(operation, http_method, path, resend:, server: :api, except: {}, container: nil,
                  container_only: false, waits: false, max_per_page: nil, filters: {})
        new(operation: operation, http_method: http_method, path: path, server: server,
            resend: resend, except: except, container: container, container_only: container_only,
            waits: waits, max_per_page: max_per_page, filters: filters)
      end
    end
  end
end
