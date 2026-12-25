# frozen_string_literal: true

module Permit
  module Internal
    # The class of {Permit::UNSET}.
    class Unset
      def inspect = 'Permit::UNSET'
      alias to_s inspect
    end
  end

  # Says that the caller gave no value. It is the default of the filters of a list, and of the
  # fields of an object that can be left out, because nil is a value of its own: the null of JSON.
  #
  # Most other options, such as `per_page`, `context` and `timeout`, have a default of their own,
  # and raise an `ArgumentError` for it.
  UNSET = Internal::Unset.new.freeze
end
