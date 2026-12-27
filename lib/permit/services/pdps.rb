# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The configurations of the PDPs of an environment. A refresh tells PDPs to read all their data
    # again now, for example after a change in an external data source. A refresh needs an API key
    # with write or admin access to the environment.
    class Pdps < Internal::Service
      # Reads one page of the PDP configurations. They do not have the API keys of the PDPs.
      # {ApiKeys#get_environment_key} returns the key of an environment.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::PdpConfigRead>] the page
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(page: 1, per_page: nil)
        page(Routes::PDPS_LIST, Models::PdpConfigRead, page, per_page)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::PdpConfigRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(page: 1, per_page: nil)
        pages(Routes::PDPS_LIST, Models::PdpConfigRead, page, per_page)
      end

      # Tells every PDP of the environment to read its data again. This does not wait until they
      # have done so.
      #
      #     permit.pdps.refresh(reason: 'The staff list changed')
      #
      # @param request [Models::PdpDataRefreshRequest, Hash] the reason, which the logs show. It can
      #   be left out. The API refuses a shard ID here.
      # @param fields the same as keywords, in place of `request`
      # @return [Models::PdpDataRefreshResponse] the ID of the refresh and the PDP configurations it
      #   is for
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if the environment has no PDP configuration
      # @raise [ValidationError] if the request has a shard ID, or the environment has too many PDP
      #   configurations to refresh at once
      # @raise [Error] if the call fails
      def refresh(request = UNSET, **fields)
        one(Routes::PDPS_REFRESH, Models::PdpDataRefreshResponse,
            body: body(Models::PdpDataRefreshRequest, request, fields, 'request'))
      end

      # Tells the PDP of one configuration to read its data again. This does not wait until it has
      # done so.
      #
      # @param pdp_id [String] the ID of the PDP configuration
      # @param request [Models::PdpDataRefreshRequest, Hash] the reason, which the logs show, and
      #   the shard to refresh. Both can be left out. Without a shard, all of them read their data
      #   again.
      # @param fields the same as keywords, in place of `request`
      # @return [Models::PdpDataRefreshResponse] the ID of the refresh and the PDP configuration it
      #   is for
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such PDP configuration
      # @raise [Error] if the call fails
      def refresh_pdp(pdp_id, request = UNSET, **fields)
        one(Routes::PDPS_REFRESH_PDP, Models::PdpDataRefreshResponse,
            keys: { pdp_id: pdp_id },
            body: body(Models::PdpDataRefreshRequest, request, fields, 'request'))
      end
    end
  end
end
