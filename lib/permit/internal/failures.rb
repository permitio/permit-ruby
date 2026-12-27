# frozen_string_literal: true

require_relative 'quiet'
require_relative 'retry_after'

module Permit
  module Internal
    # Makes the error for a call to one server that failed. No text in it has a credential.
    class Failures
      include Quiet

      KINDS = {
        401 => UnauthorizedError, 403 => ForbiddenError, 404 => NotFoundError, 409 => ConflictError,
        422 => ValidationError, 429 => RateLimitedError
      }.freeze
      # The fields that a message names.
      MAX_LISTED = 10

      UNKNOWN_PATH = 'If the object exists, check the API URL: the API answers an unknown path ' \
                     'like this too.'
      SAME_KEY = 'Check that the PDP runs with the same API key as this client.'
      NOT_SYNCED = 'Permit made the change, and it did not reach the PDP within the wait.'
      CONTAINER_ONLY = 'Only the PDP container serves this call. The cloud PDP does not.'
      APPROVAL_REFUSED = 'Check that the invite is not approved already, and that the email is ' \
                         'that of the invite.'
      ALL_TENANTS = "#{CONTAINER_ONLY} There, get_user_permissions without tenants returns the " \
                    'permissions of the user in every tenant.'.freeze

      def initialize(endpoint, redactor)
        @endpoint = endpoint
        @redactor = redactor
      end

      # The error for a reply with a status from 400.
      def error_reply(route, reply)
        body = ErrorBody.parse(reply.body)
        fields = body.fields.map { |field| clean_field(field) }.freeze
        parts = {
          status: reply.status, code: clean(body.code), detail: detail(body, fields),
          request_id: clean(body.id) || request_id(reply)
        }
        kind(reply.status).new(
          message(route, parts, @endpoint.pdp ? pdp_hint(route, reply) : api_hint(reply, body)),
          operation: route.operation, additional_info: @redactor.clean_json(body.info),
          **parts, **more(reply, fields)
        )
      end

      # The error for a call without a complete reply. `limit` is its time limit in seconds.
      def no_reply(route, lost, limit)
        name = route.operation
        case lost.reason
        when :too_large then unexpected(route, lost.reply, 'the body is larger than 64 MiB')
        when :timeout
          TimeoutError.new("#{name}: no complete reply from #{server} within " \
                           "#{Filters.seconds(limit)} s. #{what_to_check}", operation: name)
        else ConnectionError.new("#{name}: #{why(lost)}", operation: name)
        end
      end

      # The error for a reply that is not what the API promises. `why` can name a place in it.
      def unexpected(route, reply, why)
        status = " with status #{reply.status}" if reply
        UnexpectedResponseError.new(
          "#{route.operation}: unexpected reply#{status} from #{server}: #{@redactor.clean(why)}.",
          operation: route.operation, status: reply&.status, request_id: reply && request_id(reply)
        )
      end

      private

      def server
        "#{@endpoint.pdp ? 'the PDP' : 'the Permit API'} at #{@redactor.clean(@endpoint.address)}"
      end

      # Returns nil if nothing is left.
      def clean(text)
        text = @redactor.clean(text) if text
        text unless text.nil? || text.empty?
      end

      def clean_field(field)
        FieldError.new(location: @redactor.clean(field.location),
                       message: @redactor.clean(field.message), type: clean(field.type))
      end

      def request_id(reply) = clean(reply.headers['x-request-id'])

      def kind(status)
        KINDS.fetch(status) { status.between?(500, 599) ? ServerError : ApiError }
      end

      def more(reply, fields)
        case reply.status
        when 422 then { errors: fields }
        when 429 then { retry_after: RetryAfter.seconds(reply.headers['retry-after']) }
        else {}
        end
      end

      def detail(body, fields)
        clean([body.message, listed(fields)].compact.join(' ')) || clean(body.title)
      end

      # The fields as one text, or nothing.
      def listed(fields)
        return if fields.empty?

        texts = fields.first(MAX_LISTED).map do |field|
          field.location.empty? ? field.message : "#{field.location}: #{field.message}"
        end
        more = fields.size - MAX_LISTED
        texts << "and #{more} more" if more.positive?
        texts.join('; ')
      end

      # What this reply says can have personal data, such as the email of the invite.
      def message(route, parts, hint)
        if parts[:status] == 400 && route == Routes::USER_INVITES_APPROVE
          return summary(route, parts.except(:detail), APPROVAL_REFUSED)
        end

        summary(route, parts, hint)
      end

      def summary(route, parts, hint)
        text = "#{route.operation}: status #{parts[:status]}"
        text += " #{parts[:code]}" if parts[:code]
        text += ": #{parts[:detail]}" if parts[:detail]
        text += " (request #{parts[:request_id]})" if parts[:request_id]
        text += '.' unless text.end_with?('.')
        hint ? "#{text} #{hint}" : text
      end

      def why(lost)
        case lost.reason
        when :closed then 'the client was closed during the call.'
        when :proxy_setting
          'the proxy in the environment (https_proxy) is not a valid http URL.'
        when :proxy_password
          "no reply from #{server}, because the proxy refused its user and password."
        else "no reply from #{server} (#{@redactor.clean(lost.message)}). #{what_to_check}"
        end
      end

      def what_to_check
        if !@endpoint.pdp
          'Check the API URL, and that this machine can reach it.'
        elsif @endpoint.cloud_pdp?
          'Check that this machine can reach it.'
        elsif @endpoint.loopback?
          'Check that the PDP is running, and that the PDP URL is right. Inside a container, ' \
            'localhost is that container and not its host.'
        else
          'Check that the PDP is running, and that the PDP URL is right.'
        end
      end

      def api_hint(reply, body)
        UNKNOWN_PATH if reply.status == 404 && body == ErrorBody.new(message: 'Not Found')
      end

      def pdp_hint(route, reply)
        case reply.status
        when 401, 403 then @endpoint.cloud_pdp? ? 'Check the API key.' : SAME_KEY
        # The cloud PDP gives no body for a route that it does not serve. With a body, the object
        # does not exist.
        when 404 then container_hint(route) if reply.body.strip.empty?
        when 405, 501 then container_hint(route)
        when 424 then NOT_SYNCED
        end
      end

      def container_hint(route)
        return unless route.container_only

        route == Routes::PERMIT_CHECK_IN_ALL_TENANTS ? ALL_TENANTS : CONTAINER_ONLY
      end
    end
  end
end
