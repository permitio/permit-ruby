# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The invites for people to become users with a role in a tenant. A method that acts on one
    # invite takes its ID, because the `key` of an invite is that of the user.
    class UserInvites < Internal::Service
      # Approves a user invite. This creates the user, adds it to the tenant of the invite and
      # assigns it the role of the invite.
      #
      #     permit.user_invites.approve(invite.id, email: invite.email, key: 'jane')
      #
      # If there is already a user with the key, the API uses that user. If that user has another
      # email or none, the API stores the email and the attributes of the approval. If the user has
      # the same email already, the API ignores the attributes without an error. In that case, set
      # them with {Users#update}.
      #
      # @param invite [String] the ID of the invite
      # @param approval [Models::UserInviteApprove, Hash] the key of the user, and the email, which
      #   must be that of the invite. The attributes can be left out, and nil means the same.
      # @param fields the same as keywords, in place of `approval`
      # @return [Models::UserRead] the user, without the role that this call assigned. {Users#get}
      #   returns the user with it. For a role on a resource instance, use
      #   {Users#get_assigned_roles}.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ApiError] with status 400 if the invite is approved already, or if the email is not
      #   that of the invite. The message of this error does not repeat the text of the API, which
      #   can have personal data. {ApiError#detail} has it.
      # @raise [NotFoundError] if there is no such invite
      # @raise [Error] if the call fails
      def approve(invite, approval = UNSET, **fields)
        one(Routes::USER_INVITES_APPROVE, Models::UserRead,
            keys: { user_invite_id: invite },
            body: body(Models::UserInviteApprove, approval, fields, 'approval'))
      end

      # Creates a user invite. The API stores it and sends no email.
      #
      #     permit.user_invites.create(email: 'jane@example.com', role_id: role.id,
      #                                tenant_id: tenant.id, status: 'pending')
      #
      # The key and the names can be left out, and nil means the same. The resource instance can be
      # left out too. The role is then for the whole tenant, so nil is refused.
      #
      # @param invite [Models::UserInviteCreate, Hash] the invite to create, with the IDs of the
      #   role and the tenant, and not their keys
      # @param fields the same as keywords, in place of `invite`
      # @return [Models::UserInviteRead] the invite as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def create(invite = UNSET, **fields)
        one(Routes::USER_INVITES_CREATE, Models::UserInviteRead,
            body: body(Models::UserInviteCreate, invite, fields, 'invite'))
      end

      # Deletes a user invite.
      #
      # @param invite [String] the ID of the invite
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such invite, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(invite) = none(Routes::USER_INVITES_DELETE, keys: { user_invite_id: invite })

      # Reads a user invite.
      #
      # @param invite [String] the ID of the invite
      # @return [Models::UserInviteRead] the invite
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such invite
      # @raise [Error] if the call fails
      def get(invite)
        one(Routes::USER_INVITES_GET, Models::UserInviteRead, keys: { user_invite_id: invite })
      end

      # Reads one page of the user invites.
      #
      # @param role [String] only invites to this role
      # @param search [String] only invites whose email, key or name has this text
      # @param tenant [String] only invites to this tenant
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::UserInviteRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role or tenant
      # @raise [Error] if the call fails
      def list(role: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::USER_INVITES_LIST, Models::UserInviteRead, page, per_page,
             filters: { role:, search:, tenant: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param role [String] only invites to this role
      # @param search [String] only invites whose email, key or name has this text
      # @param tenant [String] only invites to this tenant
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::UserInviteRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such role or tenant
      # @raise [Error] if the call fails
      def all(role: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::USER_INVITES_LIST, Models::UserInviteRead, page, per_page,
              filters: { role:, search:, tenant: })
      end

      # Changes a user invite. The update has to name every field of {Models::UserInviteUpdate}. For
      # the key, the names and the resource instance, nil removes the value. None of them can be
      # left out, so that no value is removed by mistake. Take those that stay from the invite:
      #
      #     kept = invite.to_h.slice(:email, :first_name, :key, :last_name, :resource_instance_id,
      #                              :role_id, :status, :tenant_id)
      #     permit.user_invites.update(invite.id, **kept, last_name: 'Smith')
      #
      # The API only stores a new status. With the status `approved`, the invite counts as approved,
      # but there is no user and no role assignment. Use {#approve} instead.
      #
      # @param invite [String] the ID of the invite
      # @param update [Models::UserInviteUpdate, Hash] the changes, with the IDs of the role and the
      #   tenant, and not their keys
      # @param fields the same as keywords, in place of `update`
      # @return [Models::UserInviteRead] the invite after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such invite
      # @raise [Error] if the call fails
      def update(invite, update = UNSET, **fields)
        one(Routes::USER_INVITES_UPDATE, Models::UserInviteRead,
            keys: { user_invite_id: invite },
            body: body(Models::UserInviteUpdate, update, fields, 'update'))
      end
    end
  end
end
