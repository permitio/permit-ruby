# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The requests of users for access. The client uses its API key, and each method acts as the
    # user that it takes: the one who asks in {#create} and {#cancel}, and the reviewer in
    # {#approve} and {#deny}. The methods of {Elements} do the same as the logged-in user.
    #
    # These methods raise an {UnauthorizedError} also if the user or the tenant does not exist, or
    # the user is not in the tenant.
    class AccessRequests < Internal::Service
      # Refuses a role in the body of an approval, which the API would ignore.
      #
      # @api private
      def self.approval(body)
        return body unless body.key?('role')

        raise ArgumentError, 'review has a role, and approving gives the role of the request. ' \
                             'Change that first with permit.elements.' \
                             'update_access_request_reviewer.'
      end

      # Approves an access request, which gives the user who made it the role that they asked for,
      # in the tenant or on the resource instance of the request. To give another role, first change
      # the request with {Elements#update_access_request_reviewer}.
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
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReview, Hash] what the reviewer says, without a role
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the reviewer, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid, or the review has a role. Nothing is
      #   sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def approve(request, review = UNSET, config:, user:, tenant:, **fields)
        review = body(Models::AccessRequestReview, review, fields, 'review')
        one(Routes::ACCESS_REQUESTS_APPROVE, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant,
                    access_request_id: request },
            body: AccessRequests.approval(review))
      end

      # Cancels an access request. Only the user who made it can do this, while it is pending, and
      # the API refuses a user who may not manage users in the Elements configuration. For such a
      # user, use {Elements#cancel_access_request}.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param request [String] the ID of the access request
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the user who made the request, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def cancel(request, config:, user:, tenant:)
        one(Routes::ACCESS_REQUESTS_CANCEL, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant,
                    access_request_id: request })
      end

      # Creates an access request for a user.
      #
      #     permit.access_requests.create(config: 'document-access', user: 'jane', tenant: 'acme',
      #                                   details: { tenant: 'acme', role: 'editor' })
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param request [Models::AccessRequestUserCreate, Hash] what the user asks for
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the user who asks, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @param fields the same as keywords, in place of `request`
      # @return [Models::AccessRequestRead] the access request as the API stored it
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [Error] if the call fails
      def create(request = UNSET, config:, user:, tenant:, **fields)
        one(Routes::ACCESS_REQUESTS_CREATE, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant },
            body: body(Models::AccessRequestUserCreate, request, fields, 'request'))
      end

      # Denies an access request. The users who can approve it can also deny it.
      #
      # After a {ConnectionError} or a {ServerError} the server may have done it. The client does
      # not send the request again, so read the status first.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReviewDeny, Hash] what the reviewer says
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the reviewer, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [ForbiddenError] if the user may not do this, or the request is not pending
      # @raise [Error] if the call fails
      def deny(request, review = UNSET, config:, user:, tenant:, **fields)
        one(Routes::ACCESS_REQUESTS_DENY, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant,
                    access_request_id: request },
            body: body(Models::AccessRequestReviewDeny, review, fields, 'review'))
      end

      # Reads an access request. The API refuses this for a user who may not review it, also for the
      # one who made it. {#list} returns the requests of that user.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param request [String] the ID of the access request
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the reviewer, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @return [Models::AccessRequestRead] the access request
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [Error] if the call fails
      def get(request, config:, user:, tenant:)
        one(Routes::ACCESS_REQUESTS_GET, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant,
                    access_request_id: request })
      end

      # Reads one page of the access requests that a user can see.
      #
      # A user with level 1 or 2 in the configuration sees the requests of other users too. A user
      # with level 3 sees only their own.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the user as whom the call acts. This is no filter for
      #   who made the requests.
      # @param tenant [String] the key or ID of the tenant
      # @param resource [String] only requests for this resource, by its key or ID
      # @param resource_instance_id [String] only requests for this resource instance, by its ID, or
      #   by its key without the resource, such as `doc-1`. A configuration for the instances of a
      #   resource needs it: without it, the API answers with status 400. For a configuration for
      #   tenants, the API ignores it.
      # @param role [String] only requests for this role, by its key or ID
      # @param status [String] only requests with this status, one of {Models::RequestStatus}
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::AccessRequestListItem>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [Error] if the call fails
      def list(config:, user:, tenant:, resource: UNSET, resource_instance_id: UNSET, role: UNSET,
               status: UNSET, page: 1, per_page: nil)
        page(Routes::ACCESS_REQUESTS_LIST, Models::AccessRequestListItem, page, per_page,
             keys: { elements_config_id: config, user_id: user, tenant_id: tenant },
             filters: { resource:, resource_instance_id:, role:, status: })
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the user as whom the call acts. This is no filter for
      #   who made the requests.
      # @param tenant [String] the key or ID of the tenant
      # @param resource [String] only requests for this resource, by its key or ID
      # @param resource_instance_id [String] only requests for this resource instance, by its ID, or
      #   by its key without the resource, such as `doc-1`. A configuration for the instances of a
      #   resource needs it: without it, the API answers with status 400. For a configuration for
      #   tenants, the API ignores it.
      # @param role [String] only requests for this role, by its key or ID
      # @param status [String] only requests with this status, one of {Models::RequestStatus}
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::AccessRequestListItem>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [Error] if the call fails
      def all(config:, user:, tenant:, resource: UNSET, resource_instance_id: UNSET, role: UNSET,
              status: UNSET, page: 1, per_page: nil)
        pages(Routes::ACCESS_REQUESTS_LIST, Models::AccessRequestListItem, page, per_page,
              keys: { elements_config_id: config, user_id: user, tenant_id: tenant },
              filters: { resource:, resource_instance_id:, role:, status: })
      end

      # Changes the review of an access request.
      #
      # The API has refused this call for every caller so far, so expect a {ForbiddenError}. The
      # method for a logged-in user is {Elements#update_access_request_reviewer}.
      #
      # Early access: the API can change, and this method with it, also in a minor release.
      #
      # @param request [String] the ID of the access request
      # @param review [Models::AccessRequestReview, Hash] what the reviewer says
      # @param config [String] the key or ID of the Elements configuration
      # @param user [String] the key or ID of the reviewer, as whom the call acts
      # @param tenant [String] the key or ID of the tenant
      # @param fields the same as keywords, in place of `review`
      # @return [Models::AccessRequestRead] the access request after the change
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [UnauthorizedError] if there is no such user or tenant, or the user is not in the
      #   tenant
      # @raise [Error] if the call fails
      def update_reviewer(request, review = UNSET, config:, user:, tenant:, **fields)
        one(Routes::ACCESS_REQUESTS_UPDATE_REVIEWER, Models::AccessRequestRead,
            keys: { elements_config_id: config, user_id: user, tenant_id: tenant,
                    access_request_id: request },
            body: body(Models::AccessRequestReview, review, fields, 'review'))
      end
    end
  end
end
