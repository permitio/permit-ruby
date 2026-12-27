# frozen_string_literal: true

require_relative 'deadline'
require_relative 'quiet'
require_relative 'resend'
require_relative 'retry_after'

module Permit
  module Internal
    # Makes the calls to one server, from the arguments of a service to a value or an error.
    class Caller
      include Quiet

      # The first wait between two attempts is at most this long. The next ones can be twice as
      # long as the one before.
      FIRST_WAIT = 0.2
      # A server that asks for a longer wait ends the call.
      LONGEST_ASKED = 60
      # How the API says, without a code, that a user is not in a tenant.
      NOT_IN_TENANT = 'No such user found under tenant '
      # The parts of a path that come from the scope, and their names in a message.
      SCOPE = { proj_id: 'project', env_id: 'environment' }.freeze

      # `limit` is the time limit of a call in seconds.
      def initialize(config, endpoint, scope, gate, limit)
        @config = config
        @endpoint = endpoint
        @scope = scope
        @gate = gate
        @limit = limit
      end

      # The end of a call that starts now. Several requests can share it.
      def deadline(extra = 0) = Deadline.new(limit(extra))

      # Returns the value of the reply, which `type` reads. That is a model, or one of {Types}.
      # With a `deadline`, the request is a part of a call that is running. Use {#check} before
      # the first one.
      def one(call, type, deadline: nil)
        decode(call, exchange(call, deadline)) { |json| type.load(json, 'the reply') }
      end

      # Returns the value and the status of the reply.
      def with_status(call, type)
        reply = exchange(call)
        [decode(call, reply) { |json| type.load(json, 'the reply') }, reply.status]
      end

      # Makes a call whose reply says nothing. Its body is not read.
      def none(call)
        exchange(call)
        nil
      end

      # Returns one {Page} of a list. `size` can be nil.
      def page(call, item, number, size)
        rows = Types.rows(Types.model { item })
        paging = { 'page' => number.to_s, 'per_page' => size&.to_s }.compact
        reply = exchange(call.with(query: call.query.merge(paging)))
        decode(call, reply) do |json|
          Page.new(items: rows.load(json, 'the reply'), page: number,
                   total_count: count(json, 'total_count'), page_count: count(json, 'page_count'))
        end
      end

      # The scope of the client. It is asked for only if nothing else needed it before.
      def own_scope
        @gate.check
        scope(deadline)
      end

      # Raises for a closed client and for a wrong key. Sends nothing.
      def check(call)
        @gate.check
        target(call, SCOPE)
        nil
      end

      private

      def limit(extra) = [@limit + extra, Config::YEAR].min

      # If the client is closed during a call, that ends the call like a lost connection. Only at
      # its start it is a mistake of the caller.
      def exchange(call, deadline = nil)
        deadline ? target(call, SCOPE) : check(call)
        body = call.body.nil? ? nil : Json.write(call.body)
        deadline ||= deadline(call.extra_time)
        request = Request.new(http_method: call.route.http_method, headers: headers(call),
                              target: target(call, scope_keys(call, deadline)), body: body)
        raise failure(call, NoReply.new(:closed, arrived: false)) if @gate.closed?

        attempts(call, request, deadline)
      end

      # `scope` has the keys that the call does not give itself.
      def target(call, scope)
        path = Url.path(call.route.path, scope.merge(call.keys), container: @endpoint.pdp)
        "#{@endpoint.url.path}#{path}#{Url.query(call.query)}"
      end

      # The keys of the scope that the path needs, and that the call does not give.
      def scope_keys(call, deadline)
        needed = SCOPE.select { |name, _| call.route.path.include?("{#{name}}") }
        needed = needed.except(*call.keys.keys)
        return {} if needed.empty?

        found = scope(deadline).to_h
        needed.to_h do |name, word|
          key = found.fetch(word.to_sym)
          raise StateError, "The scope of this client has no #{word}." if key.nil?

          [name, key]
        end
      end

      def scope(deadline)
        lookup = Call.new(route: Routes::PERMIT_GET_SCOPE)
        found = @scope.get(deadline, @gate) { one(lookup, Scope, deadline: deadline) }
        return found if found

        raise failure(lookup, NoReply.new(@gate.closed? ? :closed : :timeout, arrived: false))
      end

      def headers(call)
        headers = {
          'Authorization' => "Bearer #{(call.bearer || @config.api_key).reveal}",
          'Accept' => 'application/json', 'Accept-Encoding' => 'identity',
          'User-Agent' => "permit-ruby/#{VERSION} (Ruby #{RUBY_VERSION})",
          'X-Permit-SDK-Language' => 'ruby', 'X-Permit-SDK-Version' => "ruby:#{VERSION}"
        }
        headers['Content-Type'] = 'application/json' unless call.body.nil?
        headers.merge(call.headers)
      end

      # Sends the request until there is a success, or an error that another attempt would not
      # change. Returns the reply of the success.
      def attempts(call, request, deadline)
        rule = Resend.rule(call.route, call.body)
        unclear = false # Whether the server may have acted on an earlier attempt.
        number = 0
        loop do
          outcome = attempt(call.route, request, deadline, number += 1)
          return outcome if outcome.is_a?(Reply) && done?(call, outcome, unclear)

          again = number <= @config.max_retries && again?(rule, outcome, unclear)
          wait = again ? wait_after(outcome, number) : nil
          raise failure(call, outcome) unless wait && deadline.allows?(wait)

          unclear ||= unclear?(outcome)
          raise failure(call, NoReply.new(:closed, arrived: unclear)) unless @gate.sleep(wait)
        end
      end

      # Returns the {Reply}, or the {NoReply}.
      def attempt(route, request, deadline, number)
        started = Deadline.now
        outcome = nil #: (Reply | NoReply)?
        begin
          outcome = @endpoint.connections.exchange(request, deadline)
        rescue NoReply => e
          outcome = e
        ensure
          @config.log.attempt(route, number, Deadline.now - started, outcome)
        end
      end

      def done?(call, reply, unclear)
        reply.status.between?(200, 299) || (unclear && gone?(call, reply))
      end

      def again?(rule, outcome, unclear)
        return Resend.after_status?(rule, outcome.status, unclear) if outcome.is_a?(Reply)

        outcome.reason == :lost && Resend.after_loss?(rule)
      end

      def unclear?(outcome)
        outcome.is_a?(Reply) ? outcome.status >= 500 : outcome.arrived
      end

      # Whether an object is gone that an earlier attempt of the same call may have deleted. With a
      # body, the 404 can be about something that the body names.
      def gone?(call, reply)
        return false unless reply.status == 404 && call.body.nil?
        return false unless call.route.http_method == 'DELETE'

        error = ErrorBody.parse(reply.body)
        return error.code == 'NOT_FOUND' if error.code

        error.message.to_s.start_with?(NOT_IN_TENANT)
      end

      # The seconds until the next attempt, or nil if the server asks for too many.
      def wait_after(outcome, number)
        asked = RetryAfter.seconds(outcome.headers['retry-after']) if outcome.is_a?(Reply)
        return asked <= LONGEST_ASKED ? asked : nil if asked

        doubled = FIRST_WAIT * (1 << (number - 1).clamp(0, 20))
        rand * [doubled, @config.max_backoff].min
      end

      def failure(call, outcome)
        failures = failures(call)
        if outcome.is_a?(NoReply)
          failures.no_reply(call.route, outcome, limit(call.extra_time))
        elsif outcome.status >= 400
          failures.error_reply(call.route, outcome)
        else
          failures.unexpected(call.route, outcome, 'it is neither a success nor an error')
        end
      end

      def failures(call)
        possible = [@config.api_key.reveal, *Redactor.with_bare(call.possible_secrets)]
        secrets = [*Redactor.long(possible), *Redactor.with_bare(call.secrets),
                   call.bearer&.reveal].compact
        Failures.new(@endpoint, Redactor.new(secrets))
      end

      def decode(call, reply)
        yield Json.read(reply.body)
      rescue Malformed => e
        raise failures(call).unexpected(call.route, reply, e.message), cause: nil
      end

      def count(json, name)
        value = json[name] if json.is_a?(Hash)
        return value if value.nil? || (value.is_a?(Integer) && !value.negative?)

        raise Malformed, "#{name} is no whole number from 0"
      end
    end
  end
end
