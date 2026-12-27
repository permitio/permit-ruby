# frozen_string_literal: true

require_relative 'auth_zen_resource'
require_relative 'auth_zen_subject'
require_relative 'model'

module Permit
  # A question to the AuthZEN API: may this subject do this action on this resource? A Hash with the
  # same fields does too.
  class AuthZenEvaluation < Model
    # @api private
    FIELDS = {
      subject: Internal::Field.of(
        'subject',
        Internal::Types.model { AuthZenSubject },
        required: true
      ),
      action: Internal::Field.of(
        'action',
        Internal::Types::TEXT,
        required: true,
        refuses: %i[blank]
      ),
      resource: Internal::Field.of(
        'resource',
        Internal::Types.model { AuthZenResource },
        required: true
      ),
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
    def initialize(subject:, action:, resource:, context: UNSET)
      super
    end

    # Who acts.
    # @return [AuthZenSubject]
    def subject = read(:subject)

    # The name of the action, such as `read`.
    # @return [String]
    def action = read(:action)

    # The object or the resource type, with its tenant.
    # @return [AuthZenResource]
    def resource = read(:resource)

    # What your own policy code can read, merged with the context of the client. The conditions of
    # user sets and resource sets cannot read it.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there is none
    def context = read(:context)
  end
end
