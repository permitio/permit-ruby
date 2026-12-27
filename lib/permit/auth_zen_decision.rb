# frozen_string_literal: true

require_relative 'model'

module Permit
  # The answer to an {AuthZenEvaluation}.
  #
  # It is an object, and in Ruby an object is always true. Ask {#allowed?}:
  #
  #     decision = permit.auth_zen.evaluation(subject: { type: 'user', id: 'jane' }, action: 'read',
  #                                           resource: { type: 'document', id: 'report-7',
  #                                                       tenant: 'acme' })
  #     show_report if decision.allowed?
  class AuthZenDecision < Model
    # @api private
    FIELDS = {
      decision: Internal::Field.of('decision', Internal::Types::BOOLEAN, required: true),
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
    def initialize(decision:, context: UNSET)
      super
    end

    # Whether the PDP allows the action.
    # @return [Boolean]
    def allowed? = decision

    # The same as {#allowed?}, under the name that AuthZEN gives it.
    # @return [Boolean]
    def decision = read(:decision)

    # What the PDP adds to the decision, such as the reason. Its content can change with the version
    # of the PDP, so do not decide by it.
    # @return [Hash{String => Object}] an empty Hash if there is none
    def context = read(:context)
  end
end
