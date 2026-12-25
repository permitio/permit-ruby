# frozen_string_literal: true

module Permit
  module Internal
    # The end of a call. It covers all attempts of the call, and the waits between them.
    class Deadline
      # Seconds on a clock that nobody can set.
      def self.now = Process.clock_gettime(Process::CLOCK_MONOTONIC)

      def initialize(seconds)
        @end = Deadline.now + seconds
      end

      # The seconds that are left. Below zero if the time is over.
      def left = @end - Deadline.now

      def passed? = left <= 0

      # The wait that did not fit before the end, or nil.
      attr_reader :refused

      # Whether a wait of so many seconds ends in time.
      def allows?(seconds)
        return true if seconds < left

        @refused = seconds
        false
      end
    end
  end
end
