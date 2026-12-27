# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    # The {Scope} of a client: that of its settings, or that of its API key. The API is asked for it
    # once, whatever the number of threads. A failed lookup is not kept.
    class ScopeSource
      include Quiet

      # A lookup that other threads can wait for. `retry_in`: it failed because its thread had no
      # time to wait so many seconds for another attempt.
      class Lookup
        attr_accessor :done, :error, :retry_in
      end

      # What says something about the API key, and not about the thread that asked.
      SHARED = [ApiError, UnexpectedResponseError].freeze

      def initialize(fixed = nil)
        @found = fixed
        @mutex = Mutex.new
        @changed = ConditionVariable.new
        @running = nil #: Lookup?
        @pid = Process.pid
      end

      # Returns the scope. The block asks the API, and runs in one thread at a time. The threads
      # that wait for it get its result, or a copy of its error. If it told them nothing, such as
      # after a timeout, or if they have the time for another attempt that it did not have, the
      # next of them asks. Returns nil if the time of the caller is over while another thread asks,
      # or if `gate`, that of its client, is closed then.
      def get(deadline, gate, &)
        until @found
          mine = Lookup.new
          begin
            running = join(mine) or next
            return run(mine, deadline, &) if running.equal?(mine)
            return unless wait(running, deadline, gate)

            error = running.error
            raise copy(error), cause: nil if error && !again?(running, deadline)
          ensure # Also after Thread#kill, or the others would wait for nothing.
            finish(mine)
          end
        end
        @found
      end

      # Makes all threads that wait look at their gates.
      def wake = @mutex.synchronize { @changed.broadcast }

      private

      # Returns the running lookup, which is this one if there was none. Returns nil if the last
      # one found the scope after this call looked.
      def join(lookup)
        @mutex.synchronize do
          next if @found

          forget_after_fork
          @running ||= lookup
        end
      end

      def run(lookup, deadline)
        @found = yield
      rescue *SHARED => e
        lookup.error = e
        lookup.retry_in = deadline.refused
        raise
      end

      # Whether this call has the time for the attempt that the lookup had no time for.
      def again?(lookup, deadline)
        wait = lookup.retry_in
        !wait.nil? && deadline.allows?(wait)
      end

      # The error of another thread, without its backtrace. `raise` then sets that of this one.
      def copy(error) = error.dup.tap { |copy| copy.set_backtrace(nil) }

      def finish(lookup)
        @mutex.synchronize do
          next unless @running.equal?(lookup)

          lookup.done = true
          @running = nil
          @changed.broadcast
        end
      end

      # Returns whether the lookup ended in time, and before the gate was closed.
      def wait(lookup, deadline, gate)
        @mutex.synchronize do
          until lookup.done || gate.closed? || (left = deadline.left) <= 0
            @changed.wait(@mutex, left)
          end
          lookup.done
        end
      end

      # The thread that asks is in the parent process.
      def forget_after_fork
        return if @pid == Process.pid

        @running = nil
        @pid = Process.pid
      end
    end
  end
end
