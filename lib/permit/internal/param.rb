# frozen_string_literal: true

module Permit
  module Internal
    # The rule of one filter of a list.
    #
    # `repeated`: it takes several values. `filled`: it refuses a blank text. `switch`: only true is
    # sent. `wire`: its name in the request, or nil if that is the name of the keyword.
    Param = Data.define(:type, :repeated, :filled, :switch, :wire) do
      def self.of(type, repeated: false, filled: false, switch: false, wire: nil)
        new(type: type, repeated: repeated, filled: filled, switch: switch, wire: wire)
      end
    end
  end
end
