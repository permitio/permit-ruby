# frozen_string_literal: true

module Permit
  # A credential, such as a new API key. It prints as `[REDACTED]`, and {#reveal} gives the text.
  class Secret
    # @param text [String] the credential
    # @raise [ArgumentError] if it is no text
    def initialize(text)
      text = Internal::Types.text(text, 'text')
      # A closure keeps the text away from tools that print or serialize instance variables.
      @text = -> { text }
      freeze
    end

    # Returns the credential. Do not log it.
    #
    # @return [String]
    def reveal = @text.call

    # @return [String] a mark in place of the credential
    def inspect = '[REDACTED]'
    alias to_s inspect

    # @return [String] the same mark. `JSON.generate` and `render json:` of Rails use it.
    def as_json(*) = inspect

    # @return [String] the mark as JSON
    def to_json(*) = as_json.to_json(*)

    # Returns whether the other object is a secret with the same text.
    #
    # @param other [Object] any object. One that is no {Secret} is never equal.
    # @return [Boolean]
    def ==(other) = other.is_a?(Secret) && reveal == other.reveal
    alias eql? ==

    # @return [Integer] the same number for equal secrets
    def hash = reveal.hash

    # Raises, because `Marshal` would write the text into a cache or a queue.
    #
    # @raise [TypeError] always
    def marshal_dump = raise(TypeError, 'A Permit::Secret cannot be stored. Store what it reveals.')
  end
end
