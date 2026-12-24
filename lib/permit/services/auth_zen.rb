# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The AuthZEN Authorization API of the PDP, for an application that already uses its terms.
    class AuthZen < Internal::Service
      # @api private
      def initialize(api, config)
        super(api)
        @config = config
      end
    end
  end
end
