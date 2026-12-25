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

      # A number of a reply has at most 1000 digits in a row, so that it takes little time to read.
      TOO_MANY_DIGITS = ('0' * 1001).freeze
      ESCAPED = /\\[\\"]/
      TEXT = /"[^"]*"/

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

          check(parse(CODER, text))
        end

        # The same for the UTF-8 text of an error, which only says what went wrong. It can have a
        # number that is too large, and a name twice. Then the last value counts.
        def read_loosely(text) = parse(LOOSE_CODER, text)

        private

        def parse(coder, text)
          raise Malformed, 'a number has too many digits' if long_number?(text)

          coder.load(text)
        rescue JSON::ParserError
          raise Malformed, 'the body is not JSON', cause: nil
        end

        def strict_coder
          coder = new_coder if JSON.const_defined?(:Coder)
          return coder if coder && REFUSED.all? { |text| refuses?(coder, text) }

          raise LoadError, 'permit-sdk needs json 2.21.2 or later. ' \
                           "The json that is loaded is #{JSON::VERSION}."
        end

        def new_coder(allow_duplicate_key: false)
          JSON::Coder.new(allow_duplicate_key: allow_duplicate_key, allow_comments: false,
                          freeze: true, max_nesting: MAX_DEPTH) do |value|
            raise ArgumentError, "a #{value.class} is no JSON"
          end
        end

        def refuses?(coder, text)
          coder.load(text)
          false
        rescue JSON::ParserError
          true
        end

        # A text can have any number of digits. So where the body has many in a row, its texts are
        # taken out, and then only a number can have them.
        def long_number?(text)
          zeros = text.b.tr('1-9', '0')
          return false unless zeros.include?(TOO_MANY_DIGITS)

          zeros.gsub(ESCAPED, '').gsub(TEXT, '').include?(TOO_MANY_DIGITS)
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
      LOOSE_CODER = new_coder(allow_duplicate_key: true)
      private_constant :CODER, :ESCAPED, :LOOSE_CODER, :MAX_DEPTH, :REFUSED, :TEXT, :TOO_MANY_DIGITS
    end
  end
end
