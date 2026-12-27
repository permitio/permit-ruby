# frozen_string_literal: true

require_relative 'model'

module Permit
  # The user that a decision is about. A method that takes a user also takes the key alone, or a
  # Hash with these fields.
  #
  #     permit.check('jane', 'read', 'document')
  #     permit.check({ key: 'jane', attributes: { department: 'finance' } }, 'read', 'document')
  class User < Model
    # @api private
    FIELDS = {
      key: Internal::Field.of('key', Internal::Types::TEXT, required: true, refuses: %i[blank]),
      first_name: Internal::Field.of(
        'first_name',
        Internal::Types::TEXT,
        null: :left_out,
        redacted: true
      ),
      last_name: Internal::Field.of(
        'last_name',
        Internal::Types::TEXT,
        null: :left_out,
        redacted: true
      ),
      email: Internal::Field.of('email', Internal::Types::TEXT, null: :left_out, redacted: true),
      attributes: Internal::Field.of(
        'attributes',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      )
    }.freeze

    # Makes the user from what a caller gives.
    #
    # @api private
    def self.from(value, at)
      case value
      when Hash, self then super
      else new(key: Internal::Types.text(value, at))
      end
    end

    # The methods of the same names describe the parameters.
    #
    # @raise [ArgumentError] if a value cannot be sent
    def initialize(key:, first_name: UNSET, last_name: UNSET, email: UNSET, attributes: UNSET)
      super
    end

    # The key of the user in Permit, which is sent unchanged.
    # @return [String]
    def key = read(:key)

    # Only your own policy code can read it.
    # `nil` is the same as not given.
    # @return [String, nil]
    def first_name = read(:first_name)

    # Only your own policy code can read it.
    # `nil` is the same as not given.
    # @return [String, nil]
    def last_name = read(:last_name)

    # Only your own policy code can read it. To change the email that attribute-based rules read,
    # update the user in Permit.
    # `nil` is the same as not given.
    # @return [String, nil]
    def email = read(:email)

    # Attributes for attribute-based rules. In the PDP container, they win over the stored ones of
    # the same name, for this decision only. If both are Hashes, they are merged: a name that is not
    # given here keeps its stored value.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there are none
    def attributes = read(:attributes)
  end
end
