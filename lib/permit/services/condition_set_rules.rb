# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The condition set rules of an environment. A rule gives the users of a user set a permission
    # on the resources of a resource set, see {Permit::Services::ConditionSets#create}.
    class ConditionSetRules < Internal::Service
      # Creates a rule. After a server error or a connection error, the rule may exist, and
      # {Permit::Services::ConditionSetRules#list} tells.
      #
      # @param rule [Models::ConditionSetRuleCreate, Hash] the user set, the permission and the
      #   resource set
      # @param fields the same as keywords, in place of `rule`
      # @return [Array<Models::ConditionSetRuleRead>] the rules that the API created
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already such a rule
      # @raise [NotFoundError] if there is no such user set, resource set or action
      # @raise [Error] if the call fails
      def create(rule = UNSET, **fields)
        one(Routes::CONDITION_SET_RULES_CREATE,
            Types.list(Types.model { Models::ConditionSetRuleRead }),
            body: body(Models::ConditionSetRuleCreate, rule, fields, 'rule'))
      end

      # Deletes a rule.
      #
      # @param rule [Models::ConditionSetRuleRemove, Hash] the user set, the permission and the
      #   resource set
      # @param fields the same as keywords, in place of `rule`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such rule
      # @raise [Error] if the call fails
      def delete(rule = UNSET, **fields)
        none(Routes::CONDITION_SET_RULES_DELETE,
             body: body(Models::ConditionSetRuleRemove, rule, fields, 'rule'))
      end

      # Reads one page of the rules.
      #
      # @param permission [String] only the key of the action, such as `read`. Lists only the rules
      #   that give the permission to perform an action. The API finds no rule for an action that is
      #   given with its resource, such as `document:read`.
      # @param resource_set [String] the key of the resource set. Lists only the rules for a
      #   resource set.
      # @param user_set [String] the key of the user set. Lists only the rules of a user set.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ConditionSetRuleRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(permission: UNSET, resource_set: UNSET, user_set: UNSET, page: 1, per_page: nil)
        page(Routes::CONDITION_SET_RULES_LIST, Models::ConditionSetRuleRead, page, per_page,
             filters: { permission:, resource_set:, user_set: })
      end

      # Reads all pages of {Permit::Services::ConditionSetRules#list}, each one when a loop gets
      # there.
      #
      # @param permission [String] only the key of the action, such as `read`. Lists only the rules
      #   that give the permission to perform an action. The API finds no rule for an action that is
      #   given with its resource, such as `document:read`.
      # @param resource_set [String] the key of the resource set. Lists only the rules for a
      #   resource set.
      # @param user_set [String] the key of the user set. Lists only the rules of a user set.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ConditionSetRuleRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(permission: UNSET, resource_set: UNSET, user_set: UNSET, page: 1, per_page: nil)
        pages(Routes::CONDITION_SET_RULES_LIST, Models::ConditionSetRuleRead, page, per_page,
              filters: { permission:, resource_set:, user_set: })
      end
    end
  end
end
