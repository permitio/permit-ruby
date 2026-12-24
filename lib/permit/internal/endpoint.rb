# frozen_string_literal: true

require_relative 'connections'
require_relative 'quiet'

module Permit
  module Internal
    Endpoint = Data.define(:url, :pdp, :connections) { include Quiet }

    # The Permit API or a PDP: its checked URL, whether it is a PDP, and the connections to it.
    class Endpoint
      # The URL without its path, for a message.
      def address
        port = ":#{url.port}" unless url.port == url.default_port
        "#{url.scheme}://#{url.host}#{port}"
      end

      # Whether requests cross a network without encryption.
      def in_clear? = url.scheme == 'http' && !loopback?

      def loopback? = Connections.loopback?(url.hostname.to_s)

      # The cloud PDP serves no facts, and not every check.
      def cloud_pdp?
        pdp && url.hostname.to_s.downcase.delete_suffix('.') == 'cloudpdp.api.permit.io'
      end
    end
  end
end
