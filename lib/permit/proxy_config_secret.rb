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
      # @param token [String]
      # @return [ProxyConfigSecret]
      # @raise [ArgumentError] if it is no text
      def bearer(token) = new(Internal::Types.text(token, 'token'), 'Bearer')

      # Makes a user name with a password.
      #
      # @param username [String] a text without a colon
      # @param password [String]
      # @return [ProxyConfigSecret]
      # @raise [ArgumentError] if one is no text, or the user name holds a colon
      def basic(username, password)
        name = Internal::Types.text(username, 'username')
        Internal::Types.refuse(name, [:colon], 'username')
        new("#{name}:#{Internal::Types.text(password, 'password')}".freeze, 'Basic')
      end

      # Makes headers that hold the credential.
      #
      # @param values [Hash{String => String}] the values of the headers by name
      # @return [ProxyConfigSecret]
      # @raise [ArgumentError] if it is no Hash of texts
      def headers(values)
        new(Internal::Types.map(Internal::Types::TEXT).cast(values, 'headers'), 'Headers')
      end

      # Makes what a reply has. A text does not say what it is.
      #
      # @api private
      def read(value) = new(value, value.is_a?(Hash) ? 'Headers' : nil)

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

    # @return [String] a mark in place of the credential
    def inspect = '[REDACTED]'
    alias to_s inspect

    # Whether the other object holds the same credential.
    #
    # @return [Boolean]
    def ==(other) = other.is_a?(ProxyConfigSecret) && reveal == other.reveal
    alias eql? ==

    # @return [Integer] the same number for equal credentials
    def hash = reveal.hash

    # @raise [TypeError] always, so that no cache or queue stores the credential
    def marshal_dump
      raise TypeError, 'A Permit::ProxyConfigSecret cannot be stored. Store what it reveals.'
    end
  end
end
