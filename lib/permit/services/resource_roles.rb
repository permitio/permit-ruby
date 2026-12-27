# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The roles of a resource, and their derivations. A user has such a role on one instance of the
    # resource, such as `editor` on one document. The roles in a whole tenant are in {Roles}.
    #
    # A role derivation gives the role to users who have another role on a related resource. For
    # example, the owner of a folder is an editor of each document in it.
    class ResourceRoles < Internal::Service
      # Reads the roles that a role extends, those that they extend, and so on.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @return [Array<Models::ResourceRoleRead>] the roles
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role
      # @raise [Error] if the call fails
      def ancestors(resource, role)
        one(Routes::RESOURCE_ROLES_ANCESTORS,
            Types.nested('roles', Types.rows(Types.model { Models::ResourceRoleRead })),
            keys: { resource_id: resource, role_id: role })
      end

      # Adds permissions to a role of a resource, which keeps those that it has.
      #
      #     permit.resource_roles.assign_permissions('document', 'editor', ['read', 'write'])
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @param permissions [Array<String>] the permissions, each only the key of an action or an
      #   action group of the resource, such as `read` and not `document:read`
      # @return [Models::ResourceRoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource, role, action or action group
      # @raise [Error] if the call fails
      def assign_permissions(resource, role, permissions)
        one(Routes::RESOURCE_ROLES_ASSIGN_PERMISSIONS, Models::ResourceRoleRead,
            keys: { resource_id: resource, role_id: role },
            body: { 'permissions' => texts(permissions, 'permissions') })
      end

      # Creates a role of a resource.
      #
      #     permit.resource_roles.create('document', key: 'editor', name: 'Editor',
      #                                              permissions: ['read', 'write'])
      #
      # @param resource [String] the key or ID of the resource
      # @param role [Models::ResourceRoleCreate, Hash] the role to create
      # @param fields the same as keywords, in place of `role`
      # @return [Models::ResourceRoleRead] the role as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the resource already has a role with this key
      # @raise [NotFoundError] if there is no such resource, or the role names a permission or a
      #   role that the resource does not have
      # @raise [Error] if the call fails
      def create(resource, role = UNSET, **fields)
        one(Routes::RESOURCE_ROLES_CREATE, Models::ResourceRoleRead,
            keys: { resource_id: resource },
            body: body(Models::ResourceRoleCreate, role, fields, 'role'))
      end

      # Creates a role derivation, which gives a role to users who have another role on a related
      # resource. Here, the owner of a folder becomes an editor of each document in it:
      #
      #     rule = { role: 'owner', on_resource: 'folder', linked_by_relation: 'parent' }
      #     permit.resource_roles.create_role_derivation('document', 'editor', rule)
      #
      # The API does not keep the settings of the rule, so users have the role without them from
      # this call on. For a rule with settings, use {#update} instead: give it all rules that the
      # role is to have in `granted_to`, with the settings of the new one.
      #
      # @param resource [String] the key or ID of the resource of the role that users get
      # @param role [String] the key or ID of the role that users get
      # @param rule [Models::DerivedRoleRuleCreate, Hash] the role that users must have, its
      #   resource, and the relation between the two resources
      # @param fields the same as keywords, in place of `rule`
      # @return [Models::DerivedRoleRuleRead] the rule
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if the role already has this derivation
      # @raise [NotFoundError] if there is no such resource, role or relation
      # @raise [Error] if the call fails
      def create_role_derivation(resource, role, rule = UNSET, **fields)
        one(Routes::RESOURCE_ROLES_CREATE_ROLE_DERIVATION, Models::DerivedRoleRuleRead,
            keys: { resource_id: resource, role_id: role },
            body: body(Models::DerivedRoleRuleCreate, rule, fields, 'rule'))
      end

      # Deletes a role of a resource with everything that belongs to it: its permissions, its
      # assignments to users and its derivations. The API also deletes the derivations that give
      # other roles to users who have this one. The roles that extend it stay, without the
      # permissions that they had from it.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role, unless an earlier attempt of
      #   this call may have deleted it
      # @raise [Error] if the call fails
      def delete(resource, role)
        none(Routes::RESOURCE_ROLES_DELETE, keys: { resource_id: resource, role_id: role })
      end

      # Deletes a role derivation. It takes the same rule as {#create_role_derivation}.
      #
      # @param resource [String] the key or ID of the resource of the role that users get
      # @param role [String] the key or ID of the role that users get
      # @param rule [Models::DerivedRoleRuleDelete, Hash] the role that users must have, its
      #   resource, and the relation between the two resources
      # @param fields the same as keywords, in place of `rule`
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource, role or derivation, also if an
      #   earlier attempt of this call may have removed the derivation
      # @raise [Error] if the call fails
      def delete_role_derivation(resource, role, rule = UNSET, **fields)
        none(Routes::RESOURCE_ROLES_DELETE_ROLE_DERIVATION,
             keys: { resource_id: resource, role_id: role },
             body: body(Models::DerivedRoleRuleDelete, rule, fields, 'rule'))
      end

      # Reads the roles that extend a role, those that extend them, and so on.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @return [Array<Models::ResourceRoleRead>] the roles
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role
      # @raise [Error] if the call fails
      def descendants(resource, role)
        one(Routes::RESOURCE_ROLES_DESCENDANTS,
            Types.nested('roles', Types.rows(Types.model { Models::ResourceRoleRead })),
            keys: { resource_id: resource, role_id: role })
      end

      # Reads a role of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @return [Models::ResourceRoleRead] the role
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role
      # @raise [Error] if the call fails
      def get(resource, role)
        one(Routes::RESOURCE_ROLES_GET, Models::ResourceRoleRead,
            keys: { resource_id: resource, role_id: role })
      end

      # Reads one page of the roles of a resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ResourceRoleRead>] the page, which is empty if there is no such
      #   resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(resource, page: 1, per_page: nil)
        page(Routes::RESOURCE_ROLES_LIST, Models::ResourceRoleRead, page, per_page,
             keys: { resource_id: resource })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.resource_roles.all('document').each { |role| puts role.key }
      #
      # @param resource [String] the key or ID of the resource
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ResourceRoleRead>] the items of all pages, or none if there is no
      #   such resource
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(resource, page: 1, per_page: nil)
        pages(Routes::RESOURCE_ROLES_LIST, Models::ResourceRoleRead, page, per_page,
              keys: { resource_id: resource })
      end

      # Removes permissions from a role of a resource. Permissions that the role does not have are
      # skipped without an error, and so is a permission that is given with its resource.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @param permissions [Array<String>] the permissions, each only the key of an action or an
      #   action group of the resource, such as `read` and not `document:read`
      # @return [Models::ResourceRoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role
      # @raise [Error] if the call fails
      def remove_permissions(resource, role, permissions)
        one(Routes::RESOURCE_ROLES_REMOVE_PERMISSIONS, Models::ResourceRoleRead,
            keys: { resource_id: resource, role_id: role },
            body: { 'permissions' => texts(permissions, 'permissions') })
      end

      # Changes a role of a resource. Fields that the update leaves out stay as they are, and each
      # field that it has replaces the whole old value, except for `granted_to`, see
      # {Models::DerivedRoleBlockEdit}. To add or remove single permissions, use
      # {#assign_permissions} and {#remove_permissions}.
      #
      # @param resource [String] the key or ID of the resource
      # @param role [String] the key or ID of the role
      # @param update [Models::ResourceRoleUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::ResourceRoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role, or the update names a
      #   permission or a role that the resource does not have
      # @raise [Error] if the call fails
      def update(resource, role, update = UNSET, **fields)
        one(Routes::RESOURCE_ROLES_UPDATE, Models::ResourceRoleRead,
            keys: { resource_id: resource, role_id: role },
            body: body(Models::ResourceRoleUpdate, update, fields, 'update'))
      end

      # Replaces the conditions for all derivations of a role, including those that it gets later.
      #
      #     permit.resource_roles.update_role_derivation_conditions(
      #       'document', 'editor', no_direct_roles_on_object: true
      #     )
      #
      # @param resource [String] the key or ID of the resource of the role that users get
      # @param role [String] the key or ID of the role that users get
      # @param conditions [Models::RoleDerivationSettings, Hash] the new conditions. A condition
      #   that is left out is false.
      # @param fields the same as keywords, in place of `conditions`
      # @return [Models::RoleDerivationSettings] the conditions after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such resource or role
      # @raise [Error] if the call fails
      def update_role_derivation_conditions(resource, role, conditions = UNSET, **fields)
        one(Routes::RESOURCE_ROLES_UPDATE_ROLE_DERIVATION_CONDITIONS,
            Models::RoleDerivationSettings,
            keys: { resource_id: resource, role_id: role },
            body: body(Models::RoleDerivationSettings, conditions, fields, 'conditions'))
      end
    end
  end
end
