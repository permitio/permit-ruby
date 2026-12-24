# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # Policy guards, which set permissions for several projects at once and lock them there. A guard
    # scope names the projects, and its rules are the permissions.
    #
    # Guards belong to the organization of the API key. The project and the environment of the
    # client do not apply. The calls need an API key of the organization with admin access. With the
    # key of a project or an environment, {Permit::Services::PolicyGuards#list_scopes} gives no
    # scopes and no error, also when there is one. The other calls then fail with a forbidden or a
    # not-found error.
    class PolicyGuards < Internal::Service
      # Adds a project to a guard scope. The API does this in a task. Check
      # {Permit::Models::TaskResultPolicyGuardScopeRead#status} of the reply: a task that failed, or
      # is not done when the wait ends, is not an error of the call.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param project [Models::PolicyGuardScopeAssociate, Hash] the project to add, by its key or
      #   ID
      # @param wait [Numeric] how many seconds the API waits for the task, at most 60. The timeout
      #   of the call is longer by this time.
      # @param fields the same as keywords, in place of `project`
      # @return [Models::TaskResultPolicyGuardScopeRead] the task, with the guard scope if it is
      #   done. {Permit::Services::PolicyGuards#get_scope} gives the projects of the scope, and this
      #   one does not.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope or project
      # @raise [ConflictError] if the guard scope already has the project
      # @raise [Error] if the call fails
      def associate_project(scope, project = UNSET, wait: UNSET, **fields)
        one(Routes::POLICY_GUARDS_ASSOCIATE_PROJECT, Models::TaskResultPolicyGuardScopeRead,
            keys: { policy_guard_scope_id: scope },
            body: body(Models::PolicyGuardScopeAssociate, project, fields, 'project'),
            **waiting(wait, zero: false))
      end

      # Creates a rule, which allows or denies a permission in every project of the guard scope and
      # locks it there. The API does this in a task. Check
      # {Permit::Models::TaskResultPolicyGuardScopeRead#status} of the reply: a task that failed, or
      # is not done when the wait ends, is not an error of the call.
      #
      # Permit applies the rule to the environments in a background task, which can end after the
      # reply. Before you rely on the rule, check that the permission is as you want it in each
      # environment of the projects, for example with {Permit::Services::Roles#get} for a role or
      # with {Permit::Services::ConditionSetRules#list} for a user set.
      #
      # The rule needs a role or a user set, not both, also if it has a resource set. Use only
      # letters, digits, `-` and `_` in its keys and in the names of its attributes. Give the name
      # of an attribute alone, without `user.` or `resource.` before it, as
      # {Permit::Models::PolicyGuardConditionSet} says.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param rule [Models::PolicyGuardRuleCreate, Hash] the rule to create
      # @param wait [Numeric] how many seconds the API waits for the task, at most 60. The timeout
      #   of the call is longer by this time.
      # @param fields the same as keywords, in place of `rule`
      # @return [Models::TaskResultPolicyGuardScopeRead] the task, with the guard scope if it is
      #   done. {Permit::Services::PolicyGuards#get_scope} gives the projects of the scope, and this
      #   one does not.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope
      # @raise [ConflictError] if the scope already has this rule, also with another `is_allowed`,
      #   or one that only has a set more. Delete that rule first.
      # @raise [Error] if the call fails
      def create_rule(scope, rule = UNSET, wait: UNSET, **fields)
        one(Routes::POLICY_GUARDS_CREATE_RULE, Models::TaskResultPolicyGuardScopeRead,
            keys: { policy_guard_scope_id: scope },
            body: body(Models::PolicyGuardRuleCreate, rule, fields, 'rule'),
            **waiting(wait, zero: false))
      end

      # Creates a guard scope. An organization has at most one.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [Models::PolicyGuardScopeCreate, Hash] the guard scope to create
      # @param fields the same as keywords, in place of `scope`
      # @return [Models::PolicyGuardScopeRead] the guard scope as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such project
      # @raise [ConflictError] if the organization already has a guard scope
      # @raise [Error] if the call fails
      def create_scope(scope = UNSET, **fields)
        one(Routes::POLICY_GUARDS_CREATE_SCOPE, Models::PolicyGuardScopeRead,
            body: body(Models::PolicyGuardScopeCreate, scope, fields, 'scope'))
      end

      # Deletes the rule for a permission. Name the role, or both the user set and the resource set,
      # as the rule has them. If a set is left out, the API can delete a rule that has one.
      #
      # This does not undo what the rule did. A permission that it gave stays in the projects. To
      # take it away, use {Permit::Services::Roles#remove_permissions} or
      # {Permit::Services::ConditionSetRules#delete} in each environment.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param rule [Models::PolicyGuardRuleItem, Hash] the permission, with the role or the sets of
      #   the rule
      # @param fields the same as keywords, in place of `rule`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope or rule
      # @raise [Error] if the call fails
      def delete_rule(scope, rule = UNSET, **fields)
        none(Routes::POLICY_GUARDS_DELETE_RULE,
             keys: { policy_guard_scope_id: scope },
             body: body(Models::PolicyGuardRuleItem, rule, fields, 'rule'))
      end

      # Deletes a guard scope. After this, no project of the organization is guarded. The
      # permissions that its rules gave stay in the projects, see
      # {Permit::Services::PolicyGuards#delete_rule}.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope, unless an earlier attempt of this
      #   call may have deleted it
      # @raise [Error] if the call fails
      def delete_scope(scope)
        none(Routes::POLICY_GUARDS_DELETE_SCOPE, keys: { policy_guard_scope_id: scope })
      end

      # Removes a project from a guard scope. The permissions that the rules gave stay in the
      # project, see {Permit::Services::PolicyGuards#delete_rule}.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param project [Models::PolicyGuardScopeAssociate, Hash] the project to remove, by its key
      #   or ID
      # @param fields the same as keywords, in place of `project`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope or project
      # @raise [Error] if the call fails
      def disassociate_project(scope, project = UNSET, **fields)
        none(Routes::POLICY_GUARDS_DISASSOCIATE_PROJECT,
             keys: { policy_guard_scope_id: scope },
             body: body(Models::PolicyGuardScopeAssociate, project, fields, 'project'))
      end

      # Reads a guard scope.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @return [Models::PolicyGuardScopeRead] the guard scope
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope
      # @raise [Error] if the call fails
      def get_scope(scope)
        one(Routes::POLICY_GUARDS_GET_SCOPE, Models::PolicyGuardScopeRead,
            keys: { policy_guard_scope_id: scope })
      end

      # Reads one page of the rules of a guard scope.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::PolicyGuardRuleRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope
      # @raise [Error] if the call fails
      def list_rules(scope, page: 1, per_page: nil)
        page(Routes::POLICY_GUARDS_LIST_RULES, Models::PolicyGuardRuleRead, page, per_page,
             keys: { policy_guard_scope_id: scope })
      end

      # Reads all pages of {Permit::Services::PolicyGuards#list_rules}, each one when a loop gets
      # there.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param scope [String] the key or ID of the guard scope
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::PolicyGuardRuleRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such guard scope
      # @raise [Error] if the call fails
      def all_rules(scope, page: 1, per_page: nil)
        pages(Routes::POLICY_GUARDS_LIST_RULES, Models::PolicyGuardRuleRead, page, per_page,
              keys: { policy_guard_scope_id: scope })
      end

      # Reads one page of the guard scopes.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::PolicyGuardScopeRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_scopes(page: 1, per_page: nil)
        page(Routes::POLICY_GUARDS_LIST_SCOPES, Models::PolicyGuardScopeRead, page, per_page)
      end

      # Reads all pages of {Permit::Services::PolicyGuards#list_scopes}, each one when a loop gets
      # there.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::PolicyGuardScopeRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_scopes(page: 1, per_page: nil)
        pages(Routes::POLICY_GUARDS_LIST_SCOPES, Models::PolicyGuardScopeRead, page, per_page)
      end
    end
  end
end
