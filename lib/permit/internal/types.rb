# frozen_string_literal: true

require 'time'

module Permit
  module Internal
    # How a value is read from the caller (`cast`), read from a reply (`load`) and written into a
    # body (`dump`). `at` says where the value is, for the message of an error. A message about the
    # input of a caller names the class of a value, and never the value.
    module Types
      BLANK = /\A[[:space:]]*\z/

      class << self
        # A frozen String of the caller's text, which can be a Symbol.
        def text(value, at)
          value = value.name if value.is_a?(Symbol)
          raise ArgumentError, "#{at} is #{kind(value)}. Use a String." unless value.is_a?(String)

          text = String.new(value).encode(Encoding::UTF_8)
          raise ArgumentError, "#{at} is not valid UTF-8." unless text.valid_encoding?

          text.freeze
        rescue EncodingError
          raise ArgumentError, "#{at} is not valid UTF-8.", cause: nil
        end

        # The members of a caller's Hash with String names. 'a' and :a are the same name.
        def members(hash, at)
          found = {} #: Hash[String, untyped]
          hash.each do |name, value|
            name = text(name, "a name in #{at}")
            raise ArgumentError, "#{at} has the name #{name.inspect} twice." if found.key?(name)

            found[name] = value
          end
          found
        end

        # Applies rules that the kit calls `refuses` to a text or a list of texts.
        def refuse(value, rules, at)
          texts = value.is_a?(Array) ? value : [value]
          problem = rules.filter_map { |rule| problem(rule, texts) }.first
          raise ArgumentError, "#{at} #{problem}" if problem

          value
        end

        # A value of a reply that has to be of a class.
        def expect(json, type, at)
          json.is_a?(type) ? json : unexpected(json, at)
        end

        def unexpected(json, at)
          raise Malformed, "#{at} is #{json.nil? ? 'null' : kind(json)}"
        end

        # What a value is, for a message.
        def kind(value)
          case value
          when nil, true, false then value.inspect
          else
            name = value.class.to_s
            "#{name.match?(/\A[AEIOU]/) ? 'an' : 'a'} #{name}"
          end
        end

        def model(&) = Model.new(&).freeze
        def list(item) = List.new(item).freeze
        def map(values) = Map.new(values).freeze
        def nested(name, type) = Nested.new(name, type).freeze
        def rows(item) = Rows.new(item).freeze

        private

        def problem(rule, texts)
          case rule
          when :empty then 'is empty. Leave it out.' if texts.empty?
          when :blank then 'is blank. It needs a value.' if texts.any?(BLANK)
          when :colon then 'holds a colon.' if texts.any? { |text| text.include?(':') }
          else raise KeyError, "There is no rule #{rule.inspect}."
          end
        end
      end

      # A text.
      class Text
        def cast(value, at) = Types.text(value, at)
        def load(json, at) = Types.expect(json, String, at)
        def dump(value) = value
      end

      # A text that is not blank in a reply. For a request, the field says so in its rules.
      class Filled < Text
        def load(json, at)
          text = super
          raise Malformed, "#{at} is blank" if BLANK.match?(text)

          text
        end
      end

      # The value of an enum. The API can know more values than this version, so any text will do.
      class Enum < Text
        def cast(value, at) = Types.refuse(super, [:blank], at)
      end

      # A whole number of any size.
      class Whole
        def cast(value, at)
          return value if value.is_a?(Integer)

          raise ArgumentError, "#{at} is #{Types.kind(value)}. Use an Integer."
        end

        def load(json, at) = Types.expect(json, Integer, at)
        def dump(value) = value
      end

      # true or false, and nothing that only counts as one of them.
      class Flag
        def cast(value, at)
          case value
          when true, false then value
          else raise ArgumentError, "#{at} is #{Types.kind(value)}. Use true or false."
          end
        end

        def load(json, at)
          case json
          when true, false then json
          else Types.unexpected(json, at)
          end
        end

        def dump(value) = value
      end

      # A time in UTC.
      class Instant
        ZONE = /(?:Z|[+-]\d\d:?\d\d)\z/i
        # `Time.iso8601` itself has no limit for the digits of a year or a fraction.
        MAX_LENGTH = 64

        # The time that ActiveSupport::TimeWithZone#getutc returns is a part of the caller's object.
        def cast(value, at)
          return value.getutc.dup.freeze if value.is_a?(Time)

          raise ArgumentError, "#{at} is #{Types.kind(value)}. Use a Time."
        end

        # `Time.iso8601` takes a time without a zone for a local one. The API means UTC.
        def load(json, at)
          text = Types.expect(json, String, at)
          raise ArgumentError if text.length > MAX_LENGTH

          time = Time.iso8601(ZONE.match?(text) ? text : "#{text}Z")
          # Ruby takes February 30 for March 2.
          raise ArgumentError unless text.upcase.start_with?(time.strftime('%FT%T'))

          time.getutc.freeze
        rescue ArgumentError
          raise Malformed, "#{at} is no time", cause: nil
        end

        def dump(value) = value.iso8601(6)
      end

      # Any value of JSON. The API stores numbers of up to 64 bits, and the PDP takes any.
      class Any
        MAX_DEPTH = 200
        STORED = (-(1 << 63)..((1 << 64) - 1))

        def initialize(stored:) = @stored = stored

        def cast(value, at, depth = 1)
          raise ArgumentError, "#{at} is nested too deep." if depth > MAX_DEPTH

          case value
          when nil, true, false then value
          when String, Symbol then Types.text(value, at)
          when Integer, Float then number(value, at)
          when Array then value.map { |item| cast(item, at, depth + 1) }.freeze
          when Hash
            Types.members(value, at).transform_values { |item| cast(item, at, depth + 1) }.freeze
          else
            raise ArgumentError, "#{at} holds #{Types.kind(value)}. Use text, a number, true, " \
                                 'false, nil, an Array or a Hash.'
          end
        end

        def load(json, _at) = json
        def dump(value) = value

        private

        def number(value, at)
          if value.is_a?(Float) && !value.finite?
            raise ArgumentError, "#{at} holds #{value}, which JSON does not have."
          elsif @stored && !stored?(value)
            raise ArgumentError, "#{at} holds a number outside -2^63 to 2^64-1. Send it as text."
          end

          value
        end

        # JSON has the Float -2^63 with fewer digits, as -9.223372036854776e+18, and that is less
        # than -2^63.
        def stored?(value)
          STORED.cover?(value) && (value.is_a?(Integer) || value > STORED.begin)
        end
      end

      # An object with any names, whose values have one type.
      class Map
        def initialize(values) = @values = values

        def cast(value, at)
          raise ArgumentError, "#{at} is #{Types.kind(value)}. Use a Hash." unless value.is_a?(Hash)

          members = Types.members(value, at)
          members.transform_values { |item| @values.cast(item, "a value in #{at}") }.freeze
        end

        # The names can be personal data, so the place of a problem does not have them.
        def load(json, at)
          members = Types.expect(json, Hash, at)
          members.transform_values { |item| @values.load(item, "#{at}.*") }.freeze
        end

        def dump(value) = value.transform_values { |item| @values.dump(item) }
      end

      # A list whose items have one type.
      class List
        def initialize(item) = @item = item

        def cast(value, at)
          unless value.is_a?(Array)
            raise ArgumentError, "#{at} is #{Types.kind(value)}. Use an Array."
          end

          value.map.with_index { |item, i| @item.cast(item, "#{at}[#{i}]") }.freeze
        end

        def load(json, at)
          items = Types.expect(json, Array, at)
          items.map.with_index { |item, i| @item.load(item, "#{at}[#{i}]") }.freeze
        end

        def dump(value) = value.map { |item| @item.dump(item) }
      end

      # One text or several. It is always read and written as a list.
      class Texts
        def cast(value, at)
          value.is_a?(Array) ? LIST.cast(value, at) : [TEXT.cast(value, at)].freeze
        end

        def load(json, at) = json.is_a?(String) ? [json].freeze : LIST.load(json, at)
        def dump(value) = value
      end

      # A model. The block names its class, so that the files of the models load in any order.
      class Model
        def initialize(&model) = @model = model
        def cast(value, at) = @model.call.from(value, at)
        def load(json, at) = @model.call.load(json, at)
        def dump(value) = value.dump
      end

      # One field of an object in a reply. The rest is not read.
      class Nested
        def initialize(name, type)
          @name = name
          @type = type
        end

        def load(json, at)
          object = Types.expect(json, Hash, at)
          raise Malformed, "#{at}.#{@name} is missing" unless object.key?(@name)

          @type.load(object[@name], "#{at}.#{@name}")
        end
      end

      # The items of a reply that is a plain list, or a page with the list in `data`.
      class Rows
        def initialize(item)
          @list = List.new(item)
          @page = Nested.new('data', @list)
        end

        def load(json, at) = (json.is_a?(Hash) ? @page : @list).load(json, at)
      end

      # A credential as a {Secret}.
      class Credential
        def cast(value, at) = value.is_a?(Secret) ? value : Secret.new(Types.text(value, at))
        def load(json, at) = Secret.new(Types.expect(json, String, at))
        def dump(value) = value.reveal
      end

      # The credential of a proxy config.
      class ProxyCredential
        def cast(value, at)
          return value if value.is_a?(ProxyConfigSecret)

          raise ArgumentError, "#{at} is #{Types.kind(value)}. Use a Permit::ProxyConfigSecret."
        end

        def load(json, at)
          ProxyConfigSecret.read(json.is_a?(String) ? json : HEADERS.load(json, at))
        end

        def dump(value) = value.sent
      end

      TEXT = Text.new.freeze
      FILLED = Filled.new.freeze
      ENUM = Enum.new.freeze
      INTEGER = Whole.new.freeze
      BOOLEAN = Flag.new.freeze
      TIME = Instant.new.freeze
      ANY = Any.new(stored: false).freeze
      STORED = Any.new(stored: true).freeze
      LIST = list(TEXT)
      HEADERS = map(TEXT)
      TEXTS = Texts.new.freeze
      SECRET = Credential.new.freeze
      PROXY_SECRET = ProxyCredential.new.freeze
    end
  end
end
