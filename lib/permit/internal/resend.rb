# frozen_string_literal: true

module Permit
  module Internal
    # When a request can be sent again without doing the operation twice.
    module Resend
      # The server failed, and may have done what was asked.
      FAILED = [500, 502, 503, 504].freeze

      class << self
        # The rule of the route, or the one that the route has for a value in this body.
        def rule(route, body)
          special = route.except.find { |name, (value, _)| body.is_a?(Hash) && body[name] == value }
          special ? special.last.last : route.resend
        end

        # `unclear`: the server may have acted on an earlier request of the same call. A conflict
        # can then come from that request.
        def after_status?(rule, status, unclear)
          case status
          when 429 then rule != :never
          when 409 then rule == :if_failed_or_conflict || (rule == :if_failed && unclear)
          when *FAILED then after_loss?(rule)
          else false
          end
        end

        # After a request without a complete reply.
        def after_loss?(rule) = %i[if_failed if_failed_or_conflict].include?(rule)
      end
    end
  end
end
