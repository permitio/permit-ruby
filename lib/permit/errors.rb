# frozen_string_literal: true

module Permit
  # A call that failed. The SDK never turns a failure into a decision: a check that raises did not
  # allow or deny anything.
  #
  # A mistake of the program is no `Permit::Error`: a wrong argument raises `ArgumentError`, and a
  # call that the client cannot make raises {StateError}.
  #
  # To treat a failed check as a denial, rescue the error:
  #
  #     def may_read?(permit, user, resource)
  #       permit.check(user, 'read', resource)
  #     rescue Permit::Error => e
  #       warn "No access, because the check failed: #{e.message}"
  #       false
  #     end
  #
  # The message holds no API key and no body of a request.
  class Error < StandardError
    # @return [String, nil] the operation that failed, such as `check` or `get_user`
    attr_reader :operation

    # @param message [String, nil] what went wrong
    # @param operation [String, nil] the operation that failed, such as `check` or `get_user`
    def initialize(message = nil, operation: nil)
      super(message)
      @operation = operation
    end
  end

  # An error reply of the Permit API or a PDP. Common statuses have a class of their own, such as
  # {NotFoundError}.
  class ApiError < Error
    # @return [Integer, nil] the HTTP status, such as 404
    attr_reader :status

    # @return [String, nil] the error code of the API, such as `NOT_FOUND`
    attr_reader :code

    # What the API says about the error, without credentials. With status 400 from
    # {Services::UserInvites#approve} it can have personal data, so do not log it there. The message
    # does not repeat it.
    #
    # @return [String, nil]
    attr_reader :detail

    # @return [String, nil] the ID by which the Permit support finds the request
    attr_reader :request_id

    # The details that the API adds to some errors. Their form depends on the error, and can change.
    #
    # @return [Object, nil] a frozen Hash or Array, a text, a number, or true or false
    attr_reader :additional_info

    # @param message [String, nil] what went wrong
    # @param operation [String, nil] the operation that failed, such as `check` or `get_user`
    # @param status [Integer, nil] the HTTP status of the reply, such as 404
    # @param code [String, nil] the error code of the API, such as `NOT_FOUND`
    # @param detail [String, nil] what the API says about the error
    # @param request_id [String, nil] the ID by which the Permit support finds the request
    # @param additional_info [Object, nil] the details that the API adds to some errors
    def initialize(message = nil, operation: nil, status: nil, code: nil, detail: nil,
                   request_id: nil, additional_info: nil)
      super(message, operation: operation)
      @status = status
      @code = code
      @detail = detail
      @request_id = request_id
      @additional_info = additional_info
    end
  end

  # The API key is not valid, or does not belong to the server (status 401).
  class UnauthorizedError < ApiError; end

  # The API key is not allowed to do this (status 403).
  class ForbiddenError < ApiError; end

  # There is no such object (status 404).
  class NotFoundError < ApiError; end

  # The request conflicts with what is stored, such as a key that exists (status 409).
  class ConflictError < ApiError; end

  # A field of a request that the server refused.
  #
  # @!attribute [r] location
  #   @return [String] where the field is, such as `body.email`, or an empty text
  # @!attribute [r] message
  #   @return [String] why the server refused it
  # @!attribute [r] type
  #   @return [String, nil] the kind of the mistake, such as `value_error.missing`
  FieldError = Data.define(:location, :message, :type)

  # The server did not accept a value of the request (status 422).
  class ValidationError < ApiError
    # @return [Array<FieldError>] the fields that failed, or an empty Array if the server names none
    attr_reader :errors

    # @param message [String, nil] what went wrong
    # @param errors [Array<FieldError>] the fields that failed, each with the reason
    # @param rest what {ApiError} takes
    def initialize(message = nil, errors: [], **rest)
      super(message, **rest)
      @errors = errors
    end
  end

  # The server got too many requests (status 429).
  class RateLimitedError < ApiError
    # @return [Integer, nil] how many seconds the server asks to wait, or nil if it does not say
    attr_reader :retry_after

    # @param message [String, nil] what went wrong
    # @param retry_after [Integer, nil] how many seconds the server asks to wait
    # @param rest what {ApiError} takes
    def initialize(message = nil, retry_after: nil, **rest)
      super(message, **rest)
      @retry_after = retry_after
    end
  end

  # The server failed (status 500 to 599).
  class ServerError < ApiError; end

  # The API or the PDP gave no complete reply. The server may still have done what was asked.
  class ConnectionError < Error; end

  # The call did not end within its time limit.
  class TimeoutError < ConnectionError; end

  # A reply that is not what the API promises, such as a decision that is neither true nor false.
  class UnexpectedResponseError < Error
    # @return [Integer, nil] the HTTP status
    attr_reader :status

    # @return [String, nil] the ID by which the Permit support finds the request
    attr_reader :request_id

    # @param message [String, nil] what went wrong
    # @param operation [String, nil] the operation that failed, such as `check` or `get_user`
    # @param status [Integer, nil] the HTTP status of the reply, such as 404
    # @param request_id [String, nil] the ID by which the Permit support finds the request
    def initialize(message = nil, operation: nil, status: nil, request_id: nil)
      super(message, operation: operation)
      @status = status
      @request_id = request_id
    end
  end

  # A call that this client cannot make, such as one after `close`. It is a mistake of the program,
  # so it is no {Error}.
  class StateError < StandardError; end
end
