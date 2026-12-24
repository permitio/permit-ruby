# frozen_string_literal: true

module Permit
  module Internal
    # The rule of one field of a model.
    #
    # `required` in a request: the caller has to name it, also with nil. In a reply: it has to be
    # there. `nullable`: a required field of a reply can be null. `null` says what nil means in a
    # request:
    #   :clears    it is sent, and removes the value
    #   :always    it is sent, and so is null if the caller does not name the field
    #   :left_out  the field is not sent
    #   nil        it is refused
    # `default`: what a reply without a value means.
    # `redacted`: no text form shows the value.
    # `refuses`: which texts are refused, see {Types.refuse}.
    Field = Data.define(:wire, :type, :required, :nullable, :null, :default, :redacted, :refuses) do
      def self.of(wire, type, required: false, nullable: false, null: nil, default: nil,
                  redacted: false, refuses: [])
        new(wire: wire, type: type, required: required, nullable: nullable, null: null,
            default: default.freeze, redacted: redacted, refuses: refuses)
      end
    end
  end
end
