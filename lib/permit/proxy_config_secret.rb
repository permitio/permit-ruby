# frozen_string_literal: true

module Permit
  # The credential that the Permit proxy adds to the requests that it sends on. It prints as
  # `[REDACTED]`.
  #
  # It gives the proxy config its `auth_mechanism`, so there is no need to set that. A text that was
  # read from a proxy config does not say whether it is a token, or a user name and a password. To
  # create a proxy config with it, also set the `auth_mechanism` that was read.
  class ProxyConfigSecret
    # The API gives this in place of a credential, and keeps the stored one if it gets this.
    MASK = '********'
    private_constant :MASK

    class << self
      # Makes a bearer token.
      #
      # @param token [String] the token alone, without the word `Bearer`
      # @return [ProxyConfigSecret] a credential with the mechanism `Bearer`
      # @raise [ArgumentError] if it is no text, or blank
      def bearer(token)
        text = Internal::Types.text(token, 'token')
        refuse_blank([text], 'token is blank')
        new(text, 'Bearer')
      end

      # Makes a user name with a password. One of the two can be empty.
      #
      # @param username [String] a text without a colon
      # @param password [String] the password that belongs to the user name
      # @return [ProxyConfigSecret] a credential with the mechanism `Basic`
      # @raise [ArgumentError] if one is no text, both are blank, or the user name holds a colon
      def basic(username, password)
        name = Internal::Types.text(username, 'username')
        Internal::Types.refuse(name, [:colon], 'username')
        word = Internal::Types.text(password, 'password')
        refuse_blank([name + word], 'username and password are blank')
        new("#{name}:#{word}".freeze, 'Basic')
      end

      # Makes headers that hold the credential.
      #
      # @param values [Hash{String => String}] the values of the headers by name
      # @return [ProxyConfigSecret] a credential with the mechanism `Headers`
      # @raise [ArgumentError] if it is no Hash of texts, has no header, or a value is blank
      def headers(values)
        texts = Internal::Types::HEADERS.cast(values, 'headers')
        refuse_blank(texts.values,
                     texts.empty? ? 'headers is empty' : 'a value in headers is blank')
        new(texts, 'Headers')
      end

      # Makes what a reply has. A text does not say what it is.
      #
      # @api private
      def read(value) = new(value, value.is_a?(Hash) ? 'Headers' : nil)

      # Raises if there is no text, or one is blank. `problem` says so.
      #
      # @api private
      def refuse_blank(texts, problem)
        return if texts.any? && texts.none?(Internal::Types::BLANK)

        raise ArgumentError, "#{problem}. For a proxy config without a credential, set secret " \
                             'and auth_mechanism to nil.'
      end

      private :new
    end

    # The `auth_mechanism` that belongs to the credential: `Bearer`, `Basic` or `Headers`.
    #
    # @return [String, nil] nil if the credential is a text that was read from a proxy config
    attr_reader :mechanism

    # @api private
    def initialize(value, mechanism)
      # A closure keeps the value away from tools that print or serialize instance variables.
      @value = -> { value }
      @mechanism = value == MASK ? nil : mechanism
      freeze
    end

    # Returns the token, the user name and the password with a colon between them, or the headers.
    # Do not log it.
    #
    # @return [String, Hash{String => String}]
    def reveal = @value.call

    # Returns the credential for a request. One that was read from a proxy config can be blank, and
    # is not sent.
    #
    # @api private
    def sent
      value = reveal
      texts = if value.is_a?(Hash) then value.values
              # The first colon can stand between a user name and a password.
              else [mechanism == 'Bearer' ? value : value.sub(':', '')]
              end
      self.class.refuse_blank(texts, 'secret has no credential')
      value
    end

    # @return [String] a mark in place of the credential
    def inspect = '[REDACTED]'
    alias to_s inspect

    # @return [String] the same mark. `JSON.generate` and `render json:` of Rails use it.
    def as_json(*) = inspect

    # @return [String] the mark as JSON
    def to_json(*) = as_json.to_json(*)

    # Returns whether the other object holds the same credential.
    #
    # @param other [Object] any object. One that is no {ProxyConfigSecret} is never equal.
    # @return [Boolean]
    def ==(other) = other.is_a?(ProxyConfigSecret) && reveal == other.reveal
    alias eql? ==

    # @return [Integer] the same number for equal credentials
    def hash = reveal.hash

    # Raises, because `Marshal` would write the credential into a cache or a queue.
    #
    # @raise [TypeError] always
    def marshal_dump
      raise TypeError, 'A Permit::ProxyConfigSecret cannot be stored. Store what it reveals.'
    end
  end
end
