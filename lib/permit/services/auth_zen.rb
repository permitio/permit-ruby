# frozen_string_literal: true

require_relative '../auth_zen_evaluation'
require_relative '../auth_zen_decision'
require_relative '../internal/decisions'
require_relative '../internal/service'

module Permit
  module Services
    # The AuthZEN Authorization API of the PDP, for an application that already uses its terms.
    # {Checks#check} and the other checks ask the same PDP.
    #
    # Every request sends the context of the client. None sends its default tenant: name the tenant
    # with `tenant:` of the {AuthZenResource}.
    #
    # The searches read every page and return all results. One time limit covers all pages.
    class AuthZen < Internal::Service
      # @api private
      def initialize(api, config)
        super(api)
        @decisions = Internal::Decisions.new(api, config)
      end

      # Returns whether a subject may do an action on a resource.
      #
      #     decision = permit.auth_zen.evaluation(
      #       subject: { type: 'user', id: 'jane' },
      #       action: 'read',
      #       resource: { type: 'document', id: 'report-7', tenant: 'acme' }
      #     )
      #     show_report if decision.allowed?
      #
      # @param evaluation [AuthZenEvaluation, Hash] the question, unless you give its fields as
      #   keywords
      # @param fields the fields of an {AuthZenEvaluation}
      # @return [AuthZenDecision] the decision. In Ruby an object is always true, so ask
      #   {AuthZenDecision#allowed?}.
      # @raise [UnexpectedResponseError] if the reply is not a decision
      # @raise [Error] if the call fails in another way
      # @raise [ArgumentError] if the question is not valid
      def evaluation(evaluation = UNSET, **fields)
        @decisions.evaluation(made(AuthZenEvaluation, evaluation, fields, 'evaluation'))
      end

      # Asks several questions with one request.
      #
      #     decisions = permit.auth_zen.evaluations(questions)
      #     show_all if decisions.all?(&:allowed?)
      #
      # @param evaluations [Array<AuthZenEvaluation, Hash>] the questions. Without any, the call
      #   sends nothing.
      # @return [Array<AuthZenDecision>] one decision for each question, in the same order. In Ruby
      #   an object is always true, so ask {AuthZenDecision#allowed?} of each one.
      # @raise [UnexpectedResponseError] if the reply does not have one decision for each question
      # @raise [Error] if the call fails in another way
      # @raise [ArgumentError] if a question is not valid
      def evaluations(evaluations) = @decisions.evaluations(evaluations)

      # Returns the addresses of the API, as the PDP writes them. The cloud PDP answers this without
      # checking the API key.
      #
      # @return [Models::AuthZenMetadata]
      # @raise [Error] if the call fails
      def metadata = one(Routes::AUTH_ZEN_METADATA, Models::AuthZenMetadata)

      # Returns the subjects who may do an action on a resource.
      #
      # The PDP finds users, whatever the type is, and nobody for a resource without a tenant. The
      # PDP container finds a user whom only an attribute-based rule allows if the context has
      # `enable_abac_authorized_users` set to true. The cloud PDP never does.
      #
      # @param subject_type [String] the type of the subjects, such as `user`
      # @param action [String] the name of the action
      # @param resource [AuthZenResource, Hash] the object or the resource type
      # @param context [Hash] settings for the PDP, such as `enable_abac_authorized_users`, merged
      #   with the context of the client. Your own policy code cannot read it here.
      # @return [Array<AuthZenSubject>] the subjects, or an empty list
      # @raise [UnexpectedResponseError] if the reply is not a list of subjects
      # @raise [Error] if the call fails in another way
      # @raise [ArgumentError] if an argument is not valid
      def search_subjects(subject_type, action, resource, context: {})
        body = { 'subject' => { 'type' => @decisions.text(subject_type, 'subject_type') },
                 'action' => action_json(action), 'resource' => resource_json(resource) }
        @decisions.search(Routes::AUTH_ZEN_SEARCH_SUBJECTS, Types.model { AuthZenSubject }, body,
                          context)
      end

      # Returns the objects of a type on which a subject has a role.
      #
      # This is not a decision. The PDP does not look at the action: it finds each object on which
      # the subject has a role, whatever the role allows, and none that only a role in the tenant
      # allows. Ask {#evaluations} about the objects before you allow anything.
      #
      # A result does not name the tenant of the object, and an evaluation needs it. Add it with
      # `found.with(tenant: 'acme')` first. {Checks#get_user_permissions} names the tenant of each
      # object.
      #
      # The properties of a result are the stored attributes of the object. One that is called
      # `tenant` is left out, because an evaluation would take it for the tenant.
      #
      # An evaluation of a result sends these properties. In the PDP container, they win over the
      # attributes that the object has by then, and over those that your own policy code sets. Two
      # Hashes under one name are merged. To decide without them, add `properties: {}` to the
      # `with` above.
      #
      # @param subject [AuthZenSubject, Hash] who acts
      # @param action [String] the name of the action, which AuthZEN requires
      # @param resource_type [String] the key of the resource type, such as `document`
      # @param context [Hash] sent to the PDP, merged with the context of the client. Your own
      #   policy code cannot read it here.
      # @return [Array<AuthZenResource>] the objects, or an empty list
      # @raise [UnexpectedResponseError] if the reply is not a list of objects
      # @raise [Error] if the call fails in another way
      # @raise [ArgumentError] if an argument is not valid
      def search_resources(subject, action, resource_type, context: {})
        type = Types.refuse(@decisions.text(resource_type, 'resource_type'), %i[colon],
                            'resource_type')
        body = { 'subject' => subject_json(subject), 'action' => action_json(action),
                 'resource' => { 'type' => type } }
        @decisions.search(Routes::AUTH_ZEN_SEARCH_RESOURCES, Types.model { AuthZenResource }, body,
                          context)
      end

      # Returns the actions that the roles of a subject on a resource allow. The PDP leaves out what
      # a role in the tenant allows.
      #
      # For a whole type, the result has each action that the subject may do on at least one object
      # of the type. Ask {#evaluation} about an object before you allow anything on it.
      #
      # Pass a resource without a tenant here, because the PDP container can find nothing with one.
      # An evaluation needs it.
      #
      # @param subject [AuthZenSubject, Hash] who acts
      # @param resource [AuthZenResource, Hash] the object or the resource type
      # @param context [Hash] sent to the PDP, merged with the context of the client. Your own
      #   policy code cannot read it here.
      # @return [Array<String>] the actions, each with its resource type, such as `document:read`,
      #   or an empty list. An evaluation takes only the part after the colon.
      # @raise [UnexpectedResponseError] if the reply is not a list of actions
      # @raise [Error] if the call fails in another way
      # @raise [ArgumentError] if an argument is not valid
      def search_actions(subject, resource, context: {})
        body = { 'subject' => subject_json(subject), 'resource' => resource_json(resource) }
        @decisions.search(Routes::AUTH_ZEN_SEARCH_ACTIONS, Types.nested('name', Types::TEXT), body,
                          context)
      end

      private

      def subject_json(subject) = AuthZenSubject.from(subject, 'subject').dump
      def action_json(action) = { 'name' => @decisions.text(action, 'action') }
      def resource_json(resource) = AuthZenResource.from(resource, 'resource').dump
    end
  end
end
