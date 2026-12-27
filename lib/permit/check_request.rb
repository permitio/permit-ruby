# frozen_string_literal: true

require_relative 'model'
require_relative 'resource'
require_relative 'user'

module Permit
  # One check of {Checks#bulk_check}: may this user do this action on this resource? A Hash with the
  # same fields does too.
  class CheckRequest < Model
    # @api private
    FIELDS = {
      user: Internal::Field.of('user', Internal::Types.model { User }, required: true),
      action: Internal::Field.of(
        'action',
        Internal::Types::TEXT,
        required: true,
        refuses: %i[blank]
      ),
      resource: Internal::Field.of('resource', Internal::Types.model { Resource }, required: true),
      context: Internal::Field.of(
        'context',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      )
    }.freeze

    # The methods of the same names describe the parameters.
    #
    # @raise [ArgumentError] if a value cannot be sent
    def initialize(user:, action:, resource:, context: UNSET)
      super
    end

    # The user, who can be given as a key.
    # @return [User]
    def user = read(:user)

    # The key of the action, such as `read`.
    # @return [String]
    def action = read(:action)

    # The object or the resource type, which can be given as a text such as `document:report-7`.
    # @return [Resource]
    def resource = read(:resource)

    # What your own policy code can read, merged with the context of the client. The conditions of
    # user sets and resource sets cannot read it.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there is none
    def context = read(:context)
  end
end
