# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The condition sets of an environment. A user set holds the users, and a resource set the
    # resources, whose attributes match its conditions. A rule gives a user set a permission on a
    # resource set, see {ConditionSetRules#create}. A method that acts on one set takes the key or
    # the ID of the set.
    #
    # A set can have a parent of the same type, and for the same resource. It then holds only what
    # matches its own conditions and those of all sets above it.
    class ConditionSets < Internal::Service
      # Reads the parent of a condition set, the parent of the parent, and so on. The API gives all
      # of them in one reply.
      #
      # @param condition_set [String] the key or ID of the condition set
      # @return [Array<Models::ConditionSetRead>] the condition sets, from the parent up
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such condition set
      # @raise [Error] if the call fails
      def ancestors(condition_set)
        one(Routes::CONDITION_SETS_ANCESTORS, Types.list(Types.model { Models::ConditionSetRead }),
            keys: { condition_set_id: condition_set })
      end

      # Creates a condition set. Without a `type`, it is a user set. A resource set also needs a
      # `resource_id`, which is the key or ID of the resource. A user set cannot have one. To copy a
      # user set that was read, leave out its `resource_id`.
      #
      #     staff = { allOf: [{ allOf: [{ 'user.email' => { contains: '@example.com' } }] }] }
      #     permit.condition_sets.create(key: 'staff', name: 'Staff', conditions: staff)
      #
      #     drafts = { allOf: [{ allOf: [{ 'resource.status' => { equals: 'draft' } }] }] }
      #     permit.condition_sets.create(key: 'drafts', name: 'Drafts', type: 'resourceset',
      #                                  resource_id: 'document', conditions: drafts)
      #
      # To put it under a parent, give the ID of the parent and not its key, which the API answers
      # with an error.
      #
      # The API refuses a condition set that has no conditions. It answers with status 400, which is
      # an {ApiError} and not a {ValidationError}.
      #
      # The API also stores some conditions that it cannot apply, and this call does not report it.
      # A later {#get} can name the problem, in {Models::ConditionSetRead#render_issue}.
      #
      # @param condition_set [Models::ConditionSetCreate, Hash] the condition set to create
      # @param fields the same as keywords, in place of `condition_set`
      # @return [Models::ConditionSetRead] the condition set as the API stored it
      # @raise [ArgumentError] if an argument is not valid, or a user set has a `resource_id`.
      #   Nothing is sent then.
      # @raise [ApiError] with status 406 if the parent has another type or resource
      # @raise [ConflictError] if there is already a condition set or a role with this key
      # @raise [NotFoundError] if there is no such resource or parent
      # @raise [ValidationError] if the API does not accept the conditions. The
      #   {ApiError#additional_info} can hold a report for each problem.
      # @raise [Error] if the call fails
      def create(condition_set = UNSET, **fields)
        set = body(Models::ConditionSetCreate, condition_set, fields, 'condition_set')
        user_set = Models::ConditionSetType::USERSET
        if set.key?('resource_id') && set.fetch('type', user_set) == user_set
          raise ArgumentError, 'condition_set is a user set and has a resource_id, which only a ' \
                               "resource set has. Set type: 'resourceset', or leave out " \
                               'resource_id.'
        end

        one(Routes::CONDITION_SETS_CREATE, Models::ConditionSetRead, body: set)
      end

      # Deletes a condition set with its rules. The API also deletes all sets below it, which
      # {#descendants} returns, with their rules, so users can lose access.
      #
      # @param condition_set [String] the key or ID of the condition set
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such condition set, unless an earlier attempt of this
      #   call may have deleted it
      # @raise [Error] if the call fails
      def delete(condition_set)
        none(Routes::CONDITION_SETS_DELETE, keys: { condition_set_id: condition_set })
      end

      # Reads the condition sets whose parent is a condition set, their own children, and so on. The
      # API gives all of them in one reply.
      #
      # @param condition_set [String] the key or ID of the condition set
      # @return [Array<Models::ConditionSetRead>] the condition sets, in the order of the API
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such condition set
      # @raise [Error] if the call fails
      def descendants(condition_set)
        one(Routes::CONDITION_SETS_DESCENDANTS,
            Types.list(Types.model { Models::ConditionSetRead }),
            keys: { condition_set_id: condition_set })
      end

      # Reads a condition set.
      #
      # @param condition_set [String] the key or ID of the condition set
      # @return [Models::ConditionSetRead] the condition set
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such condition set
      # @raise [Error] if the call fails
      def get(condition_set)
        one(Routes::CONDITION_SETS_GET, Models::ConditionSetRead,
            keys: { condition_set_id: condition_set })
      end

      # Reads one page of the condition sets. The API leaves out the sets that it makes itself for
      # roles and resources. {#get} can read them.
      #
      # @param include_total_count [Boolean] whether to ask for {Page#total_count}, which is nil
      #   without this. The API marks this parameter as deprecated.
      # @param search [String] only condition sets whose name or key has this text
      # @param type [String] only sets of this type, one of {Models::ConditionSetType}
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ConditionSetRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(include_total_count: false, search: UNSET, type: UNSET, page: 1, per_page: nil)
        page(Routes::CONDITION_SETS_LIST, Models::ConditionSetRead, page, per_page,
             filters: { include_total_count:, search:, type: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.condition_sets.all(type: 'userset').each { |set| puts set.key }
      #
      # @param include_total_count [Boolean] whether to ask for the total count. It changes nothing
      #   here, because {Pages} does not show the count.
      # @param search [String] only condition sets whose name or key has this text
      # @param type [String] only sets of this type, one of {Models::ConditionSetType}
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ConditionSetRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(include_total_count: false, search: UNSET, type: UNSET, page: 1, per_page: nil)
        pages(Routes::CONDITION_SETS_LIST, Models::ConditionSetRead, page, per_page,
              filters: { include_total_count:, search:, type: })
      end

      # Changes a condition set. Fields that the update leaves out stay as they are, and each field
      # that it has replaces the whole old value. A parent is given by its ID and not its key.
      #
      # The API also stores some conditions that it cannot apply, and this call does not report it.
      # Checks then use the conditions from before this update until you correct them. A later
      # {#get} can name the problem, in {Models::ConditionSetRead#render_issue}.
      #
      # So do not empty the conditions to take access away. The API cannot apply an empty map, nor
      # an empty group in a user set without a parent, and the users keep their access. A set with a
      # parent and an empty group matches all that the parent matches. To take access away, delete
      # the rules of the set with {ConditionSetRules#delete}, or delete the set.
      #
      # @param condition_set [String] the key or ID of the condition set
      # @param update [Models::ConditionSetUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ConditionSetRead] the condition set after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ApiError] with status 406 if the parent has another type or resource, or is the
      #   condition set itself or a set below it
      # @raise [NotFoundError] if there is no such condition set or parent
      # @raise [ValidationError] if the API does not accept the conditions. The
      #   {ApiError#additional_info} can hold a report for each problem.
      # @raise [Error] if the call fails
      def update(condition_set, update = UNSET, **fields)
        one(Routes::CONDITION_SETS_UPDATE, Models::ConditionSetRead,
            keys: { condition_set_id: condition_set },
            body: body(Models::ConditionSetUpdate, update, fields, 'update'))
      end
    end
  end
end
