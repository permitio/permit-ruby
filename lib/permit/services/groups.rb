# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The groups of an environment. The members of a group are users, and they get the roles that
    # the group has on objects. A group can join another group, and its members then get the roles
    # of that group too, see {#join_group}.
    #
    # A group is an object of a resource type, which is `group` unless {#create} names another. The
    # methods take a group as `support` for the type `group`, as `team:support` for another type, or
    # by its ID. The `group_instance_key` of a returned group is the key without the type.
    #
    # A group belongs to one tenant, and its users and roles are always assigned in that tenant.
    #
    # The lists of the users, roles, children and parents of a group take the key and not the ID. In
    # those four lists, name a group with the key `direct` as `group:direct`. The API reads `direct`
    # alone as another operation.
    #
    # The API reads a key in the form of a UUID as an ID. If the key of a group has that form, put
    # `group:` in front of it too. Otherwise the API does not find the group, and the list of its
    # users is empty. Only a {Models::GroupAssignment} always takes the key alone.
    class Groups < Internal::Service
      # Gives a group a role on an object. The members of the group get the role. If the object does
      # not exist, the API creates it in the tenant of the group. Name the object by its key: the
      # API reads an ID here as the key of a new object.
      #
      #     permit.groups.assign_role_to_group('support', role: 'editor', resource: 'document',
      #                                        resource_instance: 'doc-1', tenant: 'acme')
      #
      # The `tenant` of the role is the tenant of the group. The API requires it but does not use
      # it: the role is always assigned in the tenant of the group.
      #
      # @param group [String] the key or ID of the group
      # @param role [Models::GroupAddRole, Hash] the role, the object and the tenant of the group
      # @param fields the same as keywords, in place of `role`
      # @return [Models::GroupWithMembers] the group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the object is in another tenant than the group
      # @raise [NotFoundError] if there is no such group, role or resource type
      # @raise [Error] if the call fails
      def assign_role_to_group(group, role = UNSET, **fields)
        one(Routes::GROUPS_ASSIGN_ROLE_TO_GROUP, Models::GroupWithMembers,
            keys: { group_instance_key: group },
            body: body(Models::GroupAddRole, role, fields, 'role'))
      end

      # Makes a user a member of a group. The user comes first, and then the group.
      #
      #     permit.groups.assign_user_to_group('jane', 'support', tenant: 'acme')
      #
      # The `tenant` of the assignment is the tenant of the group, not one of the user. The API
      # requires it but does not use it: the user is always assigned in the tenant of the group.
      #
      # @param user [String] the key or ID of the user
      # @param group [String] the key or ID of the group
      # @param assignment [Models::GroupAssignUser, Hash] the tenant of the group
      # @param fields the same as keywords, in place of `assignment`
      # @return [Models::GroupWithMembers] the group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group or user
      # @raise [Error] if the call fails
      def assign_user_to_group(user, group, assignment = UNSET, **fields)
        one(Routes::GROUPS_ASSIGN_USER_TO_GROUP, Models::GroupWithMembers,
            keys: { user_id: user, group_instance_key: group },
            body: body(Models::GroupAssignUser, assignment, fields, 'assignment'))
      end

      # Creates a group. If the environment does not have its resource type yet, the API creates it.
      # If the type has no role `member`, the API also creates that role, without permissions.
      #
      #     permit.groups.create(group_instance_key: 'support', group_tenant: 'acme')
      #
      # @param group [Models::GroupCreate, Hash] the group to create
      # @param fields the same as keywords, in place of `group`
      # @return [Models::GroupWithMembers] the new group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource type already has a group with this key
      # @raise [NotFoundError] if there is no such tenant
      # @raise [Error] if the call fails
      def create(group = UNSET, **fields)
        one(Routes::GROUPS_CREATE, Models::GroupWithMembers,
            body: body(Models::GroupCreate, group, fields, 'group'))
      end

      # Deletes a group. Its members lose the roles that they had through it.
      #
      # If this was the last object of its resource type, the API also deletes the role `member` of
      # the type with the permissions that you gave it. {#create} makes the role again, but without
      # permissions.
      #
      # @param group [String] the key or ID of the group
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group, unless an earlier attempt of this call may
      #   have deleted it
      # @raise [Error] if the call fails
      def delete(group) = none(Routes::GROUPS_DELETE, keys: { group_instance_key: group })

      # Reads a group, without its users and roles.
      #
      # @param group [String] the key or ID of the group
      # @return [Models::GroupRead] the group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def get(group)
        one(Routes::GROUPS_GET, Models::GroupRead, keys: { group_instance_key: group })
      end

      # Lets a group join another group of the same resource type, so that its members get the roles
      # of the group that it joins, and not the reverse.
      #
      #     permit.groups.join_group('backend', group_instance_key: 'engineering')
      #
      # Here, the members of `backend` get the roles of `engineering`. The members of `engineering`
      # get nothing from `backend`. The API calls `engineering` a child of `backend`, see
      # {#list_children}.
      #
      # If the reply is lost, the SDK does not send the request again, because the API refuses a
      # group that has joined already.
      #
      # @param member [String] the key or ID of the group that joins, such as `backend`
      # @param group [Models::GroupAssignment, Hash] the group that it joins, such as `engineering`,
      #   by its ID or by its key without the resource type
      # @param fields the same as keywords, in place of `group`
      # @return [Models::GroupWithMembers] the group that joins
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the group has joined the other one already
      # @raise [NotFoundError] if one of the groups does not exist
      # @raise [Error] if the call fails
      def join_group(member, group = UNSET, **fields)
        one(Routes::GROUPS_JOIN_GROUP, Models::GroupWithMembers,
            keys: { group_instance_key: member },
            body: body(Models::GroupAssignment, group, fields, 'group'))
      end

      # Lets a group leave a group that it joined with {#join_group}. Its members lose the roles
      # that they had through that group. Leaving a group that it has not joined also succeeds.
      #
      # @param member [String] the key or ID of the group that leaves
      # @param group [Models::GroupAssignment, Hash] the group that it leaves, by its ID or by its
      #   key without the resource type
      # @param fields the same as keywords, in place of `group`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if one of the groups does not exist, or no group of this resource
      #   type has ever joined another
      # @raise [Error] if the call fails
      def leave_group(member, group = UNSET, **fields)
        none(Routes::GROUPS_LEAVE_GROUP,
             keys: { group_instance_key: member },
             body: body(Models::GroupAssignment, group, fields, 'group'))
      end

      # Reads one page of the groups.
      #
      # @param resource [String] only the groups of this resource type, by its key or ID, such as
      #   `group`. The API answers with status 400 if the type has no role `member`, for example
      #   after its last group was deleted.
      # @param search [String] only the groups whose key contains this text
      # @param tenant [String] only the groups of this tenant, by its key or ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::GroupRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::GROUPS_LIST, Models::GroupRead, page, per_page,
             filters: { resource:, search:, tenant: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.groups.all(tenant: 'acme').each { |group| puts group.group_instance_key }
      #
      # @param resource [String] only the groups of this resource type, by its key or ID, such as
      #   `group`. The API answers with status 400 if the type has no role `member`, for example
      #   after its last group was deleted.
      # @param search [String] only the groups whose key contains this text
      # @param tenant [String] only the groups of this tenant, by its key or ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::GroupRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::GROUPS_LIST, Models::GroupRead, page, per_page,
              filters: { resource:, search:, tenant: })
      end

      # Reads one page of the children of a group: the groups that it has joined. The members of the
      # group get the roles of its children.
      #
      # Name a group from this list by its type and its key, such as `team:support`. Its `id` is the
      # ID of the relationship between the two groups, not of the group.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::GroupRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def list_children(group, page: 1, per_page: nil)
        page(Routes::GROUPS_LIST_CHILDREN, Models::GroupRead, page, per_page,
             keys: { group_instance_key: group })
      end

      # Reads all pages of {#list_children}, each one when a loop gets there.
      #
      # Name a group from this list by its type and its key, such as `team:support`. Its `id` is the
      # ID of the relationship between the two groups, not of the group.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::GroupRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def all_children(group, page: 1, per_page: nil)
        pages(Routes::GROUPS_LIST_CHILDREN, Models::GroupRead, page, per_page,
              keys: { group_instance_key: group })
      end

      # Reads one page of the parents of a group: the groups that have joined it. The members of the
      # parents get the roles of the group.
      #
      # Name a group from this list by its type and its key, such as `team:support`. Its `id` is the
      # ID of the relationship between the two groups, not of the group.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::GroupRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def list_parents(group, page: 1, per_page: nil)
        page(Routes::GROUPS_LIST_PARENTS, Models::GroupRead, page, per_page,
             keys: { group_instance_key: group })
      end

      # Reads all pages of {#list_parents}, each one when a loop gets there.
      #
      # Name a group from this list by its type and its key, such as `team:support`. Its `id` is the
      # ID of the relationship between the two groups, not of the group.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::GroupRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def all_parents(group, page: 1, per_page: nil)
        pages(Routes::GROUPS_LIST_PARENTS, Models::GroupRead, page, per_page,
              keys: { group_instance_key: group })
      end

      # Reads one page of the roles that a group has on objects. The groups that this group joined
      # are not in this list, and their roles also count for its members.
      #
      # To review or remove the access of a group, read {RelationshipTuples#all} with the group as
      # the subject, such as `group:support`. Each tuple names an object, or a group that this group
      # joined.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::GroupRoleRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def list_roles(group, page: 1, per_page: nil)
        page(Routes::GROUPS_LIST_ROLES, Models::GroupRoleRead, page, per_page,
             keys: { group_instance_key: group })
      end

      # Reads all pages of {#list_roles}, each one when a loop gets there. The groups that this
      # group joined are not in this list, and their roles also count for its members.
      #
      # To review or remove the access of a group, read {RelationshipTuples#all} with the group as
      # the subject, such as `group:support`. Each tuple names an object, or a group that this group
      # joined.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::GroupRoleRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group
      # @raise [Error] if the call fails
      def all_roles(group, page: 1, per_page: nil)
        pages(Routes::GROUPS_LIST_ROLES, Models::GroupRoleRead, page, per_page,
              keys: { group_instance_key: group })
      end

      # Reads one page of the users who are members of a group.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::GroupUserRead>] the page, without users if there is no such group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_users(group, page: 1, per_page: nil)
        page(Routes::GROUPS_LIST_USERS, Models::GroupUserRead, page, per_page,
             keys: { group_instance_key: group })
      end

      # Reads all pages of {#list_users}, each one when a loop gets there.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param group [String] the key of the group, not its ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::GroupUserRead>] the items of all pages, without users if there is no
      #   such group
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_users(group, page: 1, per_page: nil)
        pages(Routes::GROUPS_LIST_USERS, Models::GroupUserRead, page, per_page,
              keys: { group_instance_key: group })
      end

      # Takes a role on an object from a group. The `tenant` of the role is the tenant of the group,
      # as in {#assign_role_to_group}.
      #
      # If the group does not have the role, the call either succeeds or raises a {NotFoundError},
      # depending on the roles of the other groups.
      #
      # @param group [String] the key or ID of the group
      # @param role [Models::GroupAddRole, Hash] the role, the object and the tenant of the group
      # @param fields the same as keywords, in place of `role`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group, role or object. It can also mean that the
      #   group does not have the role, also if an earlier attempt of this call may have removed
      #   it.
      # @raise [Error] if the call fails
      def remove_role_from_group(group, role = UNSET, **fields)
        none(Routes::GROUPS_REMOVE_ROLE_FROM_GROUP,
             keys: { group_instance_key: group },
             body: body(Models::GroupAddRole, role, fields, 'role'))
      end

      # Removes a user from a group. The user comes first, and then the group. Removing one who is
      # not a member also succeeds. The `tenant` of the assignment is the tenant of the group, as in
      # {#assign_user_to_group}.
      #
      # @param user [String] the key or ID of the user
      # @param group [String] the key or ID of the group
      # @param assignment [Models::GroupAssignUser, Hash] the tenant of the group
      # @param fields the same as keywords, in place of `assignment`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such group or user
      # @raise [Error] if the call fails
      def remove_user_from_group(user, group, assignment = UNSET, **fields)
        none(Routes::GROUPS_REMOVE_USER_FROM_GROUP,
             keys: { user_id: user, group_instance_key: group },
             body: body(Models::GroupAssignUser, assignment, fields, 'assignment'))
      end
    end
  end
end
