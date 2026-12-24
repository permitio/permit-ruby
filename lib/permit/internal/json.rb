# frozen_string_literal: true

require 'json'

module Permit
  module Internal
    # A reply that does not have the promised form. The message says where and what, and quotes
    # nothing of the reply. The caller of the request turns it into an {UnexpectedResponseError}.
    class Malformed < StandardError; end

    # Reads and writes the bodies. An application that changes `JSON.parse` or `to_json` changes
    # nothing here.
    module Json
      # A request holds values of up to 200 levels, and needs some more around them.
      MAX_DEPTH = 220

      # What `json` has to refuse. An older version does not know the options, and ignores them.
      REFUSED = ['{"a":1,"a":2}', '{"a":1}/**/'].freeze

      class << self
        # @return [String] the text of JSON data
        def write(value)
          CODER.dump(value)
        rescue JSON::GeneratorError, JSON::NestingError
          # The message of the library quotes the value.
          raise ArgumentError, 'The request cannot be written as JSON.', cause: nil
        end

        # @return [Object] the frozen value of a body, with exact integers
        def read(body)
          text = String.new(body, encoding: Encoding::UTF_8)
          raise Malformed, 'the body is empty' if text.empty?
          raise Malformed, 'the body is not UTF-8' unless text.valid_encoding?

          check(CODER.load(text))
        rescue JSON::ParserError
          raise Malformed, 'the body is not JSON', cause: nil
        end

        private

        def strict_coder
          coder = new_coder if JSON.const_defined?(:Coder)
          return coder if coder && REFUSED.all? { |text| refuses?(coder, text) }

          raise LoadError, 'permit-sdk needs json 2.21.2 or later. ' \
                           "The json that is loaded is #{JSON::VERSION}."
        end

        def new_coder
          JSON::Coder.new(allow_duplicate_key: false, allow_comments: false, freeze: true,
                          max_nesting: MAX_DEPTH) do |value|
            raise ArgumentError, "a #{value.class} is no JSON"
          end
        end

        def refuses?(coder, text)
          coder.load(text)
          false
        rescue JSON::ParserError
          true
        end

        # Refuses what a parser takes, and JSON does not have: `1e999`, and in some versions half of
        # a surrogate pair.
        def check(value)
          case value
          when Float then raise Malformed, 'a number is too large' unless value.finite?
          when String then raise Malformed, 'a text is not Unicode' unless value.valid_encoding?
          when Array then value.each { |item| check(item) }
          when Hash then value.each { |name, member| check(name) && check(member) }
          end
          value
        end
      end

      CODER = strict_coder
      private_constant :CODER, :MAX_DEPTH, :REFUSED
    end
  end
end
