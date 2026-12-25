# frozen_string_literal: true

require 'time'

module Permit
  module Internal
    # Reads the header `Retry-After`.
    module RetryAfter
      # The largest number that counts, as in the other SDKs: 64 bits.
      MAX = 9_223_372_036_854_775_807
      # No valid value is longer.
      MAX_LENGTH = 100

      # The whole seconds that the server asks to wait, or nil without a valid value. A date in the
      # past is 0.
      def self.seconds(text, now: Time.now)
        return if text.nil? || text.length > MAX_LENGTH

        value = text.strip
        return [(Time.httpdate(value) - now).ceil, 0].max unless value.match?(/\A\d+\z/)

        number = value.to_i
        number unless number > MAX
      rescue ArgumentError
        nil
      end
    end
  end
end
