# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # Permit Elements, the embedded user interfaces.
    #
    # {#login_as} uses the API key. The other methods act as the logged-in user: they send the token
    # of that user in place of the API key, and the client does not keep it. If they raise an
    # {UnauthorizedError}, the token is not valid or no longer valid, so log the user in again. To
    # act as a user without a login, see {AccessRequests}.
    class Elements < Internal::Service
      # Approves an access request, which gives the user who made it the role that they asked for,
      # in the tenant or on the resource instance of the request. To give another role, first change
      # the request with {#update_access_request_reviewer}.
      #
      # A reviewer is a user with level 1 in the configuration, or with level 2 if the role of the
      # request is not itself at level 1. The API refuses reviewers of their own request, and a
      # request that is not pending.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReview, Hash] what the reviewer says, without a role
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid, or the review has a role. Nothing is
      #   sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def approve_access_request(config, request, review = UNSET, elements_token:, **fields)
        review = body(Models::AccessRequestReview, review, fields, 'review')
        one(Routes::ELEMENTS_APPROVE_ACCESS_REQUEST, Models::AccessRequestRead,
            keys: { elements_config_id: config, access_request_id: request },
            bearer: token(elements_token), body: AccessRequests.approval(review))
      end

      # Approves an operation approval. This gives the user who asked for it the role `_Approved_`
      # on the resource instance, and they keep it until it is unassigned.
      #
      # A reviewer is a user with the role `_Reviewer_` on the resource instance. The API refuses
      # reviewers of their own request, and a request that is not pending.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [String] the ID of the operation approval
      # @param review [Models::OperationApprovalReview, Hash] what the reviewer says
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::OperationApprovalRead] the operation approval after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def approve_operation_approval(config, approval, review = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_APPROVE_OPERATION_APPROVAL, Models::OperationApprovalRead,
            keys: { elements_config_id: config, operation_approval_id: approval },
            bearer: token(elements_token),
            body: body(Models::OperationApprovalReview, review, fields, 'review'))
      end

      # Cancels an access request. Only the user who made it can do this, while it is pending.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [String] the ID of the access request
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def cancel_access_request(config, request, elements_token:)
        one(Routes::ELEMENTS_CANCEL_ACCESS_REQUEST, Models::AccessRequestRead,
            keys: { elements_config_id: config, access_request_id: request },
            bearer: token(elements_token))
      end

      # Cancels an operation approval. Only the user who asked for it can do this, while it is
      # pending.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [String] the ID of the operation approval
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @return [Models::OperationApprovalRead] the operation approval after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def cancel_operation_approval(config, approval, elements_token:)
        one(Routes::ELEMENTS_CANCEL_OPERATION_APPROVAL, Models::OperationApprovalRead,
            keys: { elements_config_id: config, operation_approval_id: approval },
            bearer: token(elements_token))
      end

      # Creates an access request for the user.
      #
      #     permit.elements.create_access_request('document-access', elements_token: token,
      #                                           details: { tenant: 'acme', role: 'editor' })
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [Models::AccessRequestUserCreate, Hash] what the user asks for
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @param fields the same as keywords, in place of `request`
      # @return [Models::AccessRequestRead] the access request as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def create_access_request(config, request = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_CREATE_ACCESS_REQUEST, Models::AccessRequestRead,
            keys: { elements_config_id: config }, bearer: token(elements_token),
            body: body(Models::AccessRequestUserCreate, request, fields, 'request'))
      end

      # Creates an operation approval for the user. If the resource instance does not exist, the API
      # creates it, with a random key if the details name no instance.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [Models::OperationApprovalUserCreate, Hash] what the user asks for
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @param fields the same as keywords, in place of `approval`
      # @return [Models::OperationApprovalRead] the operation approval as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def create_operation_approval(config, approval = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_CREATE_OPERATION_APPROVAL, Models::OperationApprovalRead,
            keys: { elements_config_id: config }, bearer: token(elements_token),
            body: body(Models::OperationApprovalUserCreate, approval, fields, 'approval'))
      end

      # Denies an access request. The users who can approve it can also deny it.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReviewDeny, Hash] what the reviewer says
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def deny_access_request(config, request, review = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_DENY_ACCESS_REQUEST, Models::AccessRequestRead,
            keys: { elements_config_id: config, access_request_id: request },
            bearer: token(elements_token),
            body: body(Models::AccessRequestReviewDeny, review, fields, 'review'))
      end

      # Denies an operation approval. The users who can approve it can also deny it.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [String] the ID of the operation approval
      # @param review [Models::OperationApprovalReview, Hash] what the reviewer says
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::OperationApprovalRead] the operation approval after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def deny_operation_approval(config, approval, review = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_DENY_OPERATION_APPROVAL, Models::OperationApprovalRead,
            keys: { elements_config_id: config, operation_approval_id: approval },
            bearer: token(elements_token),
            body: body(Models::OperationApprovalReview, review, fields, 'review'))
      end

      # Reads an access request. The API refuses this for a user who may not review it, also for the
      # one who made it. {#list_access_requests} returns the requests of that user.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [String] the ID of the access request
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @return [Models::AccessRequestRead] the access request
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def get_access_request(config, request, elements_token:)
        one(Routes::ELEMENTS_GET_ACCESS_REQUEST, Models::AccessRequestRead,
            keys: { elements_config_id: config, access_request_id: request },
            bearer: token(elements_token))
      end

      # Reads an operation approval, as the user who asked for it or as a reviewer.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [String] the ID of the operation approval
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @return [Models::OperationApprovalRead] the operation approval
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def get_operation_approval(config, approval, elements_token:)
        one(Routes::ELEMENTS_GET_OPERATION_APPROVAL, Models::OperationApprovalRead,
            keys: { elements_config_id: config, operation_approval_id: approval },
            bearer: token(elements_token))
      end

      # Reads one page of the access requests that the user can see.
      #
      # A user with level 1 or 2 in the configuration sees the requests of other users too. A user
      # with level 3 sees only their own.
      #
      # To list the requests of one tenant, give that tenant as a filter, also if it is the one that
      # the user logged in to.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @param resource [String] only requests for this resource, by its key or ID
      # @param resource_instance_id [String] only requests for this resource instance, by its ID, or
      #   by its key without the resource, such as `doc-1`. A configuration for the instances of a
      #   resource needs it: without it, the API answers with status 400. For a configuration for
      #   tenants, the API ignores it.
      # @param role [String] only requests for this role, by its key or ID
      # @param status [String] only requests with this status, one of {Models::RequestStatus}
      # @param tenant [String] only requests in this tenant, by its key or ID
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::AccessRequestListItem>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_access_requests(config, elements_token:, resource: UNSET,
                               resource_instance_id: UNSET, role: UNSET, status: UNSET,
                               tenant: UNSET, page: 1, per_page: nil)
        page(Routes::ELEMENTS_LIST_ACCESS_REQUESTS, Models::AccessRequestListItem, page, per_page,
             keys: { elements_config_id: config }, bearer: token(elements_token),
             filters: { resource:, resource_instance_id:, role:, status:, tenant: })
      end

      # Reads all pages of {#list_access_requests}, each one when a loop gets there.
      #
      #     open = permit.elements.all_access_requests('document-access', elements_token: token,
      #                                                                   status: 'pending')
      #     open.each { |request| puts request.id }
      #
      # To list the requests of one tenant, give that tenant as a filter, also if it is the one that
      # the user logged in to.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   user, from {#login_as}
      # @param resource [String] only requests for this resource, by its key or ID
      # @param resource_instance_id [String] only requests for this resource instance, by its ID, or
      #   by its key without the resource, such as `doc-1`. A configuration for the instances of a
      #   resource needs it: without it, the API answers with status 400. For a configuration for
      #   tenants, the API ignores it.
      # @param role [String] only requests for this role, by its key or ID
      # @param status [String] only requests with this status, one of {Models::RequestStatus}
      # @param tenant [String] only requests in this tenant, by its key or ID
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::AccessRequestListItem>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all_access_requests(config, elements_token:, resource: UNSET, resource_instance_id: UNSET,
                              role: UNSET, status: UNSET, tenant: UNSET, page: 1, per_page: nil)
        pages(Routes::ELEMENTS_LIST_ACCESS_REQUESTS, Models::AccessRequestListItem, page, per_page,
              keys: { elements_config_id: config }, bearer: token(elements_token),
              filters: { resource:, resource_instance_id:, role:, status:, tenant: })
      end

      # Reads one page of the operation approvals that the user can review, in the tenant that they
      # logged in to. It leaves out what the user asked for, unless they can review it too.
      #
      # There is no method that reads all pages, because a page can be empty before the last one. To
      # read them all, set `per_page`, and read the next page while the number of the page times
      # `per_page` is less than the {Page#total_count}.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param resource [String] only operation approvals for this resource, by its key or ID
      # @param resource_instance [String] only operation approvals for this resource instance, by
      #   its key or ID
      # @param status [String] only operation approvals with this status, one of
      #   {Models::RequestStatus}
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::OperationApprovalListItem>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list_operation_approvals(config, elements_token:, resource: UNSET,
                                   resource_instance: UNSET, status: UNSET, page: 1, per_page: nil)
        page(Routes::ELEMENTS_LIST_OPERATION_APPROVALS, Models::OperationApprovalListItem, page,
             per_page,
             keys: { elements_config_id: config }, bearer: token(elements_token),
             filters: { resource:, resource_instance:, status: })
      end

      # Logs a user in to Permit Elements, in one tenant. The environment is the one that the API
      # key belongs to; the scope of the client does not change it. The key must belong to an
      # environment and have write or admin access.
      #
      # A login that the API refuses raises no error. The reply has `error` and `error_code` set and
      # no token, so check them before you use the URL.
      #
      #     login = permit.elements.login_as(user: 'jane', tenant: 'acme')
      #     raise "The login failed: #{login.error}" if login.error
      #
      #     login.redirect_url.reveal # send it only to the browser of this user
      #
      # The URL and the tokens of the reply log the user in, so do not log them.
      #
      # What your login route returns to the browser depends on the login method there. For
      # `cookie`, redirect to the URL. For `bearer` and `header`, return the JSON object
      # `{"url": "..."}` with the URL. For `supportsPrivateBrowser`, return the same object with the
      # `elements_token` as the `url`.
      #
      # @param user [String] the key or ID of the user
      # @param tenant [String] the key or ID of the tenant that the user can see
      # @return [Models::ElementsLogin] the URL to send the user to, and the tokens of the session
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def login_as(user:, tenant:)
        one(Routes::ELEMENTS_LOGIN_AS, Models::ElementsLogin,
            body: { 'user_id' => key(user, 'user'), 'tenant_id' => key(tenant, 'tenant') })
      end

      # Changes the comment of a pending access request, and the role that it asks for. If the
      # review has a role, {#approve_access_request} then gives that role. Only a user who can
      # approve the request with that role can do this.
      #
      # A review without a comment removes the earlier comment, here and when the request is
      # approved or denied. After a change of the role, {AccessRequests#list} no longer returns the
      # request, and approving it does not call the webhook of the configuration.
      # {#list_access_requests} still returns it.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReview, Hash] what the reviewer says
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def update_access_request_reviewer(config, request, review = UNSET, elements_token:, **fields)
        one(Routes::ELEMENTS_UPDATE_ACCESS_REQUEST_REVIEWER, Models::AccessRequestRead,
            keys: { elements_config_id: config, access_request_id: request },
            bearer: token(elements_token),
            body: body(Models::AccessRequestReview, review, fields, 'review'))
      end

      # Changes the comment of a pending operation approval. Only a reviewer can do this.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param approval [String] the ID of the operation approval
      # @param review [Models::OperationApprovalReview, Hash] what the reviewer says
      # @param elements_token [String, Secret] the {Models::ElementsLogin#elements_token} of the
      #   reviewer, from {#login_as}
      # @param fields the same as keywords, in place of `review`
      # @return [Models::OperationApprovalRead] the operation approval after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def update_operation_approval_reviewer(config, approval, review = UNSET, elements_token:,
                                             **fields)
        one(Routes::ELEMENTS_UPDATE_OPERATION_APPROVAL_REVIEWER, Models::OperationApprovalRead,
            keys: { elements_config_id: config, operation_approval_id: approval },
            bearer: token(elements_token),
            body: body(Models::OperationApprovalReview, review, fields, 'review'))
      end

      private

      def key(value, name) = Types.refuse(Types.text(value, name), [:blank], name)
    end
  end
end
