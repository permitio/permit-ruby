# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The environments of a project. The scope of the client does not matter here: each method takes
    # the project and the environment that it acts on.
    #
    # An API key of the organization works for every project, and the key of a project for the
    # environments of that project. The key of an environment works only for that environment, and
    # cannot create or copy one. A change needs a key with write or admin access.
    class Environments < Internal::Service
      # Copies an environment into a new or an existing environment of the same project, and waits
      # for the end of the copy. A copy can take longer than the timeout of the client, and then may
      # still end. {Permit::Services::Environments#start_copy} does not have this limit.
      #
      # It copies the policy: resources, roles, condition sets and their rules, relations and role
      # derivations. Without a scope it copies all of them. It does not copy users, tenants or role
      # assignments.
      #
      # A copy into an existing environment with the conflict strategy `overwrite` cannot be undone.
      # Objects with the same key get the values of the source. In the resources that it copies, it
      # also deletes what only the target has: attributes, actions with the permissions and rules on
      # them, and relations between these resources with their relationship tuples and role
      # derivations. A built-in resource such as `__user` keeps its own, unless the scope names it.
      # Resources and roles that only the target has stay. So do condition sets, unless the copy
      # sets `delete_target_only_condition_sets`, which works with both strategies.
      #
      # The default strategy, `fail`, changes nothing if it finds a conflict. It does not copy
      # custom policy files into an existing environment. A role that both environments have is not
      # a conflict by itself. It gets the name and the description of the source, and each
      # permission that only the source has, so its users in the target can do more than before. It
      # is a conflict if its attributes have other values, or if it would lose a permission.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment to copy from
      # @param copy [Models::EnvironmentCopy, Hash] the environment to copy into, and what to copy
      # @param fields the same as keywords, in place of `copy`
      # @return [Models::EnvironmentRead] the environment that was copied into
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if one of the environments does not exist
      # @raise [ConflictError] if the conflict strategy is `fail` and the target has a resource, a
      #   relation or a condition set of the copy, or a role that is a conflict, or for another
      #   conflict that the message names
      # @raise [ForbiddenError] if the API key may not copy, or a policy guard protects an object
      #   that the copy would change
      # @raise [Error] if the call fails
      def copy(project, environment, copy = UNSET, **fields)
        one(Routes::ENVIRONMENTS_COPY, Models::EnvironmentRead,
            keys: { proj_id: project, env_id: environment },
            body: body(Models::EnvironmentCopy, copy, fields, 'copy'))
      end

      # Creates an environment.
      #
      # @param project [String] the key or ID of the project
      # @param environment [Models::EnvironmentCreate, Hash] the environment
      # @param fields the same as keywords, in place of `environment`
      # @return [Models::EnvironmentRead] the new environment
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such project
      # @raise [ConflictError] if the project has an environment with this key
      # @raise [ForbiddenError] if the API key may not create environments in the project
      # @raise [Error] if the call fails
      def create(project, environment = UNSET, **fields)
        one(Routes::ENVIRONMENTS_CREATE, Models::EnvironmentRead,
            keys: { proj_id: project },
            body: body(Models::EnvironmentCreate, environment, fields, 'environment'))
      end

      # Deletes an environment with all its data.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such environment, unless an earlier attempt of this
      #   call may have deleted it
      # @raise [ForbiddenError] if the API key may not delete it, or a policy guard protects it
      # @raise [Error] if the call fails
      def delete(project, environment)
        none(Routes::ENVIRONMENTS_DELETE, keys: { proj_id: project, env_id: environment })
      end

      # Returns an environment.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment
      # @return [Models::EnvironmentRead] the environment
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such environment
      # @raise [Error] if the call fails
      def get(project, environment)
        one(Routes::ENVIRONMENTS_GET, Models::EnvironmentRead,
            keys: { proj_id: project, env_id: environment })
      end

      # Returns how far a copy is. With a wait, the API answers when the copy ends or the time is
      # over. The time is added to the timeout of the client.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment that the copy was started from
      # @param task_id [String] the ID of the task that {Permit::Services::Environments#start_copy}
      #   returned
      # @param wait [Numeric] how many seconds the API waits for the task, at most 60. The timeout
      #   of the call is longer by this time.
      # @return [Models::TaskResultEnvironmentRead] the task. A copy that failed has the status
      #   `failure` and the error, and is not an error of the call.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if this environment has no such task. The API keeps a task for a
      #   limited time.
      # @raise [Error] if the call fails
      def get_copy_result(project, environment, task_id, wait: UNSET)
        one(Routes::ENVIRONMENTS_GET_COPY_RESULT, Models::TaskResultEnvironmentRead,
            keys: { proj_id: project, env_id: environment, task_id: task_id }, **waiting(wait))
      end

      # Reads one page of the environments of a project. The page is empty if there is no such
      # project, and leaves out the environments that the API key may not read.
      #
      # @param project [String] the key or ID of the project
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::EnvironmentRead>] the page, without a total count
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(project, page: 1, per_page: nil)
        page(Routes::ENVIRONMENTS_LIST, Models::EnvironmentRead, page, per_page,
             keys: { proj_id: project })
      end

      # Reads all pages of {Permit::Services::Environments#list}, each one when a loop gets there.
      #
      # @param project [String] the key or ID of the project
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::EnvironmentRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(project, page: 1, per_page: nil)
        pages(Routes::ENVIRONMENTS_LIST, Models::EnvironmentRead, page, per_page,
              keys: { proj_id: project })
      end

      # Starts a copy as {Permit::Services::Environments#copy} does, which says what an existing
      # target loses, and does not wait for its end. Read the result with
      # {Permit::Services::Environments#get_copy_result} until its status is no longer `processing`.
      #
      # With a wait, the API answers when the copy ends or the time is over. The time is added to
      # the timeout of the client.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment to copy from
      # @param copy [Models::EnvironmentCopy, Hash] the environment to copy into, and what to copy
      # @param wait [Numeric] how many seconds the API waits for the task, at most 60. The timeout
      #   of the call is longer by this time.
      # @param fields the same as keywords, in place of `copy`
      # @return [Models::TaskResultEnvironmentRead] the task. A copy that failed has the status
      #   `failure` and the error, and is not an error of the call.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if one of the environments does not exist
      # @raise [Error] if the call fails
      def start_copy(project, environment, copy = UNSET, wait: UNSET, **fields)
        one(Routes::ENVIRONMENTS_START_COPY, Models::TaskResultEnvironmentRead,
            keys: { proj_id: project, env_id: environment },
            body: body(Models::EnvironmentCopy, copy, fields, 'copy'), **waiting(wait))
      end

      # Returns an environment with its statistics, such as the number of users, and its PDPs. The
      # API key needs permission to change the environment. The PDPs come without their API keys.
      # {Permit::Services::ApiKeys#get_environment_key} returns the key of the environment.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment
      # @return [Models::EnvironmentWithStatistics] the environment with its statistics
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such environment
      # @raise [ForbiddenError] if the API key may not change the environment
      # @raise [Error] if the call fails
      def stats(project, environment)
        one(Routes::ENVIRONMENTS_STATS, Models::EnvironmentWithStatistics,
            keys: { proj_id: project, env_id: environment })
      end

      # Changes an environment. What the changes leave out stays as it is.
      #
      # @param project [String] the key or ID of the project
      # @param environment [String] the key or ID of the environment
      # @param changes [Models::EnvironmentUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `changes`
      # @return [Models::EnvironmentRead] the environment after the changes
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such environment
      # @raise [ForbiddenError] if the API key may not change it, or a policy guard protects it
      # @raise [Error] if the call fails
      def update(project, environment, changes = UNSET, **fields)
        one(Routes::ENVIRONMENTS_UPDATE, Models::EnvironmentRead,
            keys: { proj_id: project, env_id: environment },
            body: body(Models::EnvironmentUpdate, changes, fields, 'changes'))
      end
    end
  end
end
