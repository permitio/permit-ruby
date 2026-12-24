# frozen_string_literal: true

require_relative 'call'
require_relative 'filters'
require_relative 'quiet'
require_relative 'types'
require_relative '../generated/routes'

module Permit
  module Internal
    # The base of the services. Each method of a service passes a {Call} to a {Caller}.
    class Service
      include Quiet

      Call = Internal::Call
      Filters = Internal::Filters
      Routes = Internal::Routes
      Types = Internal::Types
      private_constant :Call, :Filters, :Routes, :Types

      # The longest wait that the API takes, in seconds.
      MAX_WAIT = 60
      private_constant :MAX_WAIT

      # `api` is a {Caller}, or {Facts} for a service whose calls can go through the PDP.
      def initialize(api)
        @api = api
      end

      private

      # Returns the value of the reply. `type` is a model, or one of {Types}.
      def one(route, type, **parts) = @api.one(Call.new(route: route, **parts), type)

      # Makes a call that returns nothing.
      def none(route, **parts) = @api.none(Call.new(route: route, **parts))

      # Returns one {Page}. `filters:` has the values as the caller gave them, by the names in the
      # request, and `attributes:` the filters by attribute.
      def page(route, item, number, size, **parts)
        @api.page(listed(route, **parts), item, first(number), Filters.size('per_page', size))
      end

      # Returns {Pages} from this number on. The arguments are checked now, and not in the loop.
      def pages(route, item, number, size, **parts)
        call = listed(route, **parts)
        most = route.max_per_page
        size = [Filters.size('per_page', size) || most, most].min
        number = first(number)
        api = @api
        api.check(call)
        Pages.new(number) { |at| api.page(call, item, at, size) }
      end

      def listed(route, filters: {}, attributes: UNSET, **parts)
        query = Filters.query(route, filters).merge(Filters.attributes(attributes))
        Call.new(route: route, query: query, **parts)
      end

      def first(number)
        Filters.size('page', number) || raise(ArgumentError, 'page is nil. Use an Integer from 1.')
      end

      # The body of a request from a model, a Hash or the keywords of the method.
      def body(model, value, fields, name) = made(model, value, fields, name).dump

      # The same as a model.
      def made(model, value, fields, name)
        return model.from(fields, name) if UNSET.equal?(value)
        return model.from(value, name) if fields.empty?

        raise ArgumentError, "Give #{name} as one Hash or as keywords, not both: " \
                             "#{fields.keys.join(', ')}."
      end

      # The body from an Array of models or Hashes.
      def bodies(model, values, name)
        Types.list(Types.model { model }).cast(values, name).map(&:dump)
      end

      # The body from an Array of keys.
      def texts(values, name) = Types.list(Types::TEXT).cast(values, name)

      # The credential of a call that does not use the API key.
      def token(value)
        text = value.is_a?(Secret) ? value.reveal : Types.text(value, 'elements_token')
        return Secret.new(text) if text.match?(/\A[!-~]+\z/)

        raise ArgumentError, 'elements_token is blank, or has a character that a header cannot ' \
                             'hold.'
      end

      # What a call needs to wait for its result. `zero`: whether a wait of 0 is sent.
      def waiting(wait, zero: true)
        return {} if UNSET.equal?(wait)

        seconds = Config.seconds(wait, 'wait', zero: true)
        raise ArgumentError, "wait is #{wait}. Use 0 to 60 seconds." if seconds > MAX_WAIT
        return {} if seconds.zero? && !zero

        { query: { 'wait' => Filters.seconds(seconds) }, extra_time: seconds }
      end
    end
  end
end
