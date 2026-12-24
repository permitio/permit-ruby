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
    end
  end
end
