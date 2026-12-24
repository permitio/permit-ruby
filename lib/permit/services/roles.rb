# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The tenant roles of an environment. A user has such a role in a tenant, and it can grant
    # permissions on every resource. For the roles of one resource, see
    # {Permit::Services::ResourceRoles#create}.
    class Roles < Internal::Service
      # Reads the roles that a role extends, those that they extend, and so on.
      #
      # @param role [String] the key or ID of the role
      # @return [Array<Models::RoleRead>] the roles
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role
      # @raise [Error] if the call fails
      def ancestors(role)
        one(Routes::ROLES_ANCESTORS,
            Types.nested('roles', Types.rows(Types.model { Models::RoleRead })),
            keys: { role_id: role })
      end

      # Adds permissions to a role, which keeps those that it has.
      #
      # @param role [String] the key or ID of the role
      # @param permissions [Array<String>] the permissions, each an action or an action group with
      #   its resource, such as `document:read`
      # @return [Models::RoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role or permission
      # @raise [Error] if the call fails
      def assign_permissions(role, permissions)
        one(Routes::ROLES_ASSIGN_PERMISSIONS, Models::RoleRead,
            keys: { role_id: role }, body: { 'permissions' => texts(permissions, 'permissions') })
      end

      # Creates each role that does not exist, and replaces each one that does. The list can hold
      # tenant roles and roles of resources. Other roles stay as they are. If the call fails with an
      # error of the API, it changes nothing.
      #
      # This is not an {Permit::Services::Roles#update}. A role that exists loses its description,
      # its attributes and its permissions for single actions if the new definition leaves them out.
      # It keeps the roles that it extends, its derivations and its action groups. To change the
      # settings of a derivation that the role already has, use an update of the role and not this
      # call, as {Permit::Models::DerivedRoleBlockEdit} says.
      #
      # The client sends the request again after a server error or a lost reply. The roles that an
      # earlier request created are then in `updated`, not in `created`.
      #
      # @param roles [Array<Models::RoleCreateBulk, Hash>] the roles, at least one and at most 1000,
      #   and each role only once
      # @return [Models::RoleCreateBulkOperationResult] the keys of the roles that the call created
      #   and of those that it replaced, in no particular order. The key of a role of a resource has
      #   the form `document#editor`.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if a role names a resource, an action or a role that does not exist
      # @raise [Error] if the call fails
      def bulk_replace(roles)
        one(Routes::ROLES_BULK_REPLACE, Models::RoleCreateBulkOperationResult,
            body: { 'operations' => bodies(Models::RoleCreateBulk, roles, 'roles') })
      end

      # Creates a role.
      #
      # @param role [Models::RoleCreate, Hash] the role to create
      # @param fields the same as keywords, in place of `role`
      # @return [Models::RoleRead] the role as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a tenant role, a user set or a resource with this
      #   key
      # @raise [NotFoundError] if the role names a permission or a role that does not exist
      # @raise [Error] if the call fails
      def create(role = UNSET, **fields)
        one(Routes::ROLES_CREATE, Models::RoleRead,
            body: body(Models::RoleCreate, role, fields, 'role'))
      end

      # Deletes a role with everything that belongs to it: its permissions, its assignments to users
      # and its condition set rules. The roles that extend it stay, without the permissions that
      # they had from it.
      #
      # @param role [String] the key or ID of the role
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role, unless an earlier attempt of this call may
      #   have deleted it
      # @raise [Error] if the call fails
      def delete(role) = none(Routes::ROLES_DELETE, keys: { role_id: role })

      # Reads the roles that extend a role, those that extend them, and so on.
      #
      # @param role [String] the key or ID of the role
      # @return [Array<Models::RoleRead>] the roles
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role
      # @raise [Error] if the call fails
      def descendants(role)
        one(Routes::ROLES_DESCENDANTS,
            Types.nested('roles', Types.rows(Types.model { Models::RoleRead })),
            keys: { role_id: role })
      end

      # Reads a role.
      #
      # @param role [String] the key or ID of the role
      # @return [Models::RoleRead] the role
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role
      # @raise [Error] if the call fails
      def get(role) = one(Routes::ROLES_GET, Models::RoleRead, keys: { role_id: role })

      # Reads one page of the roles.
      #
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only roles that have a value
      #   for an attribute, such as `attr_tier=gold`. Send one parameter for each attribute; the
      #   list has the roles that match all of them. The API compares the text of the values, with
      #   the same case. So `true` also finds the text `"true"`, and `10` does not find a value that
      #   was saved as `10.0`.
      # @param include_total_count [Boolean] whether to ask for the total count of the page, which
      #   is missing without this. The API marks this parameter as deprecated.
      # @param search [String] lists only roles whose name or key has a text
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::RoleRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(attributes: UNSET, include_total_count: false, search: UNSET, page: 1, per_page: nil)
        page(Routes::ROLES_LIST, Models::RoleRead, page, per_page,
             attributes: attributes, filters: { include_total_count:, search: })
      end

      # Reads all pages of {Permit::Services::Roles#list}, each one when a loop gets there.
      #
      # The API sorts them by the time of creation, which is the same for all roles of one
      # {Permit::Services::Roles#bulk_replace}. If these fill more than one page, a loop can miss a
      # role or give it twice, also when nothing changes. Before you act on a role that is missing,
      # ask for it with {Permit::Services::Roles#get}.
      #
      # @param attributes [Hash] a text, a number or a boolean, sent as its text. The name of the
      #   attribute, which cannot be blank, comes after `attr_`. Lists only roles that have a value
      #   for an attribute, such as `attr_tier=gold`. Send one parameter for each attribute; the
      #   list has the roles that match all of them. The API compares the text of the values, with
      #   the same case. So `true` also finds the text `"true"`, and `10` does not find a value that
      #   was saved as `10.0`.
      # @param include_total_count [Boolean] whether to ask for the total count of the page, which
      #   is missing without this. The API marks this parameter as deprecated.
      # @param search [String] lists only roles whose name or key has a text
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::RoleRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(attributes: UNSET, include_total_count: false, search: UNSET, page: 1, per_page: nil)
        pages(Routes::ROLES_LIST, Models::RoleRead, page, per_page,
              attributes: attributes, filters: { include_total_count:, search: })
      end

      # Removes permissions from a role. Permissions that the role does not have are skipped.
      #
      # @param role [String] the key or ID of the role
      # @param permissions [Array<String>] the permissions, each an action or an action group with
      #   its resource, such as `document:read`
      # @return [Models::RoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role
      # @raise [Error] if the call fails
      def remove_permissions(role, permissions)
        one(Routes::ROLES_REMOVE_PERMISSIONS, Models::RoleRead,
            keys: { role_id: role }, body: { 'permissions' => texts(permissions, 'permissions') })
      end

      # Changes a role. Fields that the update leaves out stay as they are, and each field that it
      # has replaces the whole old value, except for `granted_to`, see
      # {Permit::Models::DerivedRoleBlockEdit}. To add or remove single permissions, use
      # {Permit::Services::Roles#assign_permissions} and
      # {Permit::Services::Roles#remove_permissions}.
      #
      # @param role [String] the key or ID of the role
      # @param update [Models::RoleUpdate, Hash] the changes
      # @param fields the same as keywords, in place of `update`
      # @return [Models::RoleRead] the role after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role, or the update names a permission or a role
      #   that does not exist
      # @raise [Error] if the call fails
      def update(role, update = UNSET, **fields)
        one(Routes::ROLES_UPDATE, Models::RoleRead,
            keys: { role_id: role }, body: body(Models::RoleUpdate, update, fields, 'update'))
      end
    end
  end
end
