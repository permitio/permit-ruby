# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    Call = Data.define(:route, :keys, :query, :body, :headers, :secrets, :possible_secrets, :bearer,
                       :extra_time) { include Quiet }

    # One call of an operation, as a service passes it on.
    #
    # `keys` has the values for the braces in the path, by name, as the caller gave them. `query` is
    # what {Filters} makes. `body` is JSON data, and nil stands for no body. `secrets` are texts
    # that no error may show, and of `possible_secrets` only those count that are long enough to be
    # credentials. One with a scheme, such as `Bearer x`, also counts without it. `bearer` is a
    # {Secret} that is sent in place of the API key. `extra_time` are the seconds that the server
    # may wait, on top of the time limit.
    class Call
      def initialize(route:, keys: {}, query: {}, body: nil, headers: {}, secrets: [],
                     possible_secrets: [], bearer: nil, extra_time: 0)
        super
      end
    end
  end
end
