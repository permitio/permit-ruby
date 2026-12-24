# frozen_string_literal: true

module Permit
  module Internal
    # The rule of one filter of a list.
    #
    # `repeated`: it takes several values. `filled`: it refuses a blank text. `switch`: only true is
    # sent.
    Param = Data.define(:type, :repeated, :filled, :switch) do
      def self.of(type, repeated: false, filled: false, switch: false)
        new(type: type, repeated: repeated, filled: filled, switch: switch)
      end
    end
  end
end
