# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    # Writes to the logger of the application, if there is one. A logger that raises changes nothing
    # for the call.
    #
    # A StandardError that another thread raises here meanwhile, such as that of a Timeout with a
    # class, looks the same and is lost. `Thread.handle_interrupt` would keep it, but it would also
    # switch off the time limits inside the logger, and in each thread that the logger starts.
    class Log
      include Quiet

      def initialize(logger)
        @logger = logger
      end

      # Writes a line about one request. It has no key, no query, no header and no body. `outcome`
      # is a {Reply} or a {NoReply}, or nil if the application ended the call.
      def attempt(route, number, seconds, outcome)
        logger = @logger
        return unless logger&.debug?

        logger.debug("#{route.operation} #{route.http_method} #{route.path}: #{text(outcome)}, " \
                     "attempt #{number}, #{(seconds * 1000).round} ms")
      rescue StandardError
        nil
      end

      def warn(text)
        @logger&.warn(text)
      rescue StandardError
        nil
      end

      private

      def text(outcome)
        case outcome
        when Reply then "status #{outcome.status}"
        when NoReply then "no reply (#{outcome.reason})"
        else 'stopped'
        end
      end
    end
  end
end
