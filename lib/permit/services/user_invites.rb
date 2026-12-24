# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The invites for people to become users with a role in a tenant.
    class UserInvites < Internal::Service
      # Approves a user invite. This creates the user, adds it to the tenant of the invite and
      # assigns it the role of the invite. If there is already a user with the key, the API uses
      # that user. If that user has another email or none, the API stores the email and the
      # attributes of the approval. If the user has the same email already, the API ignores the
      # attributes without an error. In that case, set them with {Permit::Services::Users#update}.
      #
      # The API refuses an invite that is approved already with status 400.
      #
      # @param invite [String] the ID of the invite
      # @param approval [Models::UserInviteApprove, Hash] the key of the user, and the email, which
      #   must be that of the invite
      # @param fields the same as keywords, in place of `approval`
      # @return [Models::UserRead] the user, without the role that this call assigned.
      #   {Permit::Services::Users#get} returns the user with it. For a role on a resource instance,
      #   use {Permit::Services::Users#get_assigned_roles}.
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such invite
      # @raise [Error] if the call fails
      def approve(invite, approval = UNSET, **fields)
        one(Routes::USER_INVITES_APPROVE, Models::UserRead,
            keys: { user_invite_id: invite },
            body: body(Models::UserInviteApprove, approval, fields, 'approval'))
      end

      # Creates a user invite. The API stores it and sends no email.
      #
      # @param invite [Models::UserInviteCreate, Hash] the invite to create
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
      # @param role [String] the role. Lists only the invites to a role.
      # @param search [String] lists only the invites whose email, key or name has a text
      # @param tenant [String] the tenant. Lists only the invites to a tenant.
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::UserInviteRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the options name a role or a tenant that does not exist
      # @raise [Error] if the call fails
      def list(role: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        page(Routes::USER_INVITES_LIST, Models::UserInviteRead, page, per_page,
             filters: { role:, search:, tenant: })
      end

      # Reads all pages of {Permit::Services::UserInvites#list}, each one when a loop gets there.
      #
      # @param role [String] the role. Lists only the invites to a role.
      # @param search [String] lists only the invites whose email, key or name has a text
      # @param tenant [String] the tenant. Lists only the invites to a tenant.
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::UserInviteRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the options name a role or a tenant that does not exist
      # @raise [Error] if the call fails
      def all(role: UNSET, search: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::USER_INVITES_LIST, Models::UserInviteRead, page, per_page,
              filters: { role:, search:, tenant: })
      end

      # Changes a user invite. The update needs the email, role, tenant and status, and must set or
      # clear the key, the names and the resource instance.
      #
      # The API only stores a new status. With the status `approved`, the invite counts as approved,
      # but there is no user and no role assignment. Use {Permit::Services::UserInvites#approve}
      # instead.
      #
      # @param invite [String] the ID of the invite
      # @param update [Models::UserInviteUpdate, Hash] the changes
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
