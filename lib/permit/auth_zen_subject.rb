# frozen_string_literal: true

require_relative 'model'

module Permit
  # Who acts, in the words of AuthZEN. For Permit it is a user, and its ID is the key of the user.
  # The methods of {Services::AuthZen} also take a Hash with these fields.
  class AuthZenSubject < Model
    # @api private
    FIELDS = {
      type: Internal::Field.of('type', Internal::Types::FILLED, required: true, refuses: %i[blank]),
      id: Internal::Field.of('id', Internal::Types::FILLED, required: true, refuses: %i[blank]),
      properties: Internal::Field.of(
        'properties',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      )
    }.freeze

    # The methods of the same names describe the parameters.
    #
    # @raise [ArgumentError] if a value cannot be sent
    def initialize(type:, id:, properties: UNSET)
      super
    end

    # The type, such as `user`.
    # @return [String]
    def type = read(:type)

    # The key of the user, which is sent unchanged.
    # @return [String]
    def id = read(:id)

    # The PDP reads `first_name`, `last_name` and `email` as those of the user, and the others as
    # the attributes of the user. Only your own policy code can read these three. To change the
    # email that attribute-based rules read, update the user in Permit.
    #
    # In the PDP container, the attributes win over the stored ones of the same name, and two Hashes
    # under one name are merged.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there are none
    def properties = read(:properties)
  end
end
