# frozen_string_literal: true

require_relative 'deadline'
require_relative 'quiet'

module Permit
  module Internal
    # Whether a client is open. A view has a gate of its own below that of the first client: closing
    # the view ends only the view, and closing the first client ends all.
    class Gate
      include Quiet

      def initialize(parent = nil)
        @parent = parent
        # One lock for all of them, so that closing the first one wakes who waits at a view.
        @mutex = parent ? parent.mutex : Mutex.new
        @changed = parent ? parent.changed : ConditionVariable.new
        @closed = false
      end

      # Returns the gate of a view. That of a view of a view is below the first client too, so it
      # stays open if the view in between is closed. Raises a {StateError} if this one is closed.
      def view
        check
        Gate.new(@parent || self)
      end

      def closed?
        parent = @parent
        @closed || (parent ? parent.closed? : false)
      end

      # Raises a {StateError} if the client is closed.
      def check
        raise StateError, 'The client is closed.' if closed?
      end

      def close
        @mutex.synchronize do
          @closed = true
          @changed.broadcast
        end
      end

      # Waits. Returns false at once if the client is closed, also if that happens meanwhile.
      def sleep(seconds)
        limit = Deadline.new(seconds)
        @mutex.synchronize do
          until closed? || (left = limit.left) <= 0
            @changed.wait(@mutex, left)
          end
          !closed?
        end
      end

      protected

      attr_reader :mutex, :changed
    end
  end
end
