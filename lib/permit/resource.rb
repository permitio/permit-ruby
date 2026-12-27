# frozen_string_literal: true

require_relative 'model'

module Permit
  # The resource that a decision is about: one object, or a whole type. A method that takes a
  # resource also takes a Hash with these fields, or a text. The first colon in the text ends the
  # type.
  #
  #     permit.check('jane', 'read', 'document')            # may she read documents at all?
  #     permit.check('jane', 'read', 'document:report-7')   # one object
  #     permit.check('jane', 'read', { type: 'document', key: 'report-7', tenant: 'acme' })
  class Resource < Model
    # @api private
    FIELDS = {
      type: Internal::Field.of(
        'type',
        Internal::Types::TEXT,
        required: true,
        refuses: %i[blank colon]
      ),
      key: Internal::Field.of('key', Internal::Types::TEXT, refuses: %i[blank]),
      tenant: Internal::Field.of('tenant', Internal::Types::TEXT, refuses: %i[blank]),
      attributes: Internal::Field.of(
        'attributes',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      ),
      context: Internal::Field.of(
        'context',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      )
    }.freeze

    class << self
      # Makes the resource from what a caller gives.
      #
      # @api private
      def from(value, at)
        case value
        when Hash, self then super
        else parse(Internal::Types.text(value, at))
        end
      end

      private

      def parse(text)
        type, colon, key = text.partition(':')
        colon.empty? ? new(type: type) : new(type: type, key: key)
      end
    end

    # The methods of the same names describe the parameters.
    #
    # @raise [ArgumentError] if a value cannot be sent
    def initialize(type:, key: UNSET, tenant: UNSET, attributes: UNSET, context: UNSET)
      super
    end

    # The key of the type, such as `document`. It cannot have a colon.
    # @return [String]
    def type = read(:type)

    # The key of the object, without its type. Leave it out to ask about the type and not about one
    # object. The roles that a user has on one object do not count then.
    # `nil` is refused, because it would turn a question about an object into one about its type.
    # @return [String, nil]
    def key = read(:key)

    # The key of the tenant. If it is left out, the client sends its default tenant.
    #
    # The PDP counts the roles that the user has in this tenant, and does not compare it with the
    # tenant of the stored object. Take the key from your own data, not from the request.
    # `nil` is refused, because the default tenant can be another one than you mean.
    # @return [String, nil]
    def tenant = read(:tenant)

    # Attributes for attribute-based rules. In the PDP container, they win over the stored ones of
    # the same name, for this decision only. If both are Hashes, they are merged: a name that is not
    # given here keeps its stored value.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there are none
    def attributes = read(:attributes)

    # A context of the resource, which only your own policy code can read. The client adds the
    # tenant as `tenant`, unless the context has that name or the call is
    # {Checks#check_in_all_tenants}.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there is none
    def context = read(:context)
  end
end
