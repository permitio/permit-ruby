# frozen_string_literal: true

module Permit
  module Internal
    # The class of {Permit::UNSET}.
    class Unset
      def inspect = 'Permit::UNSET'
      alias to_s inspect
    end
  end

  # Says that the caller gave no value. It is the default of everything that can be left out,
  # because nil is a value of its own: the null of JSON.
  UNSET = Internal::Unset.new.freeze
end
