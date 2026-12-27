# frozen_string_literal: true

module Permit
  # The base of the classes in `Permit::Models`: an object that the API takes or gives. It cannot
  # change after it is made, and neither can the Hashes and Arrays in it.
  #
  #     user = Permit::Models::UserUpdate.new(email: nil, attributes: { level: 4 })
  #     user.email            # => nil
  #     user.key?(:email)     # => true: null is sent, which removes the e-mail
  #     user.key?(:last_name) # => false: nothing is sent, and the name stays
  #
  # Where a method takes a model, it takes a Hash with the same fields too.
  class Model
    class << self
      # The rule of each field by its name.
      #
      # @api private
      def fields = const_get(:FIELDS)

      # Makes the model from what a caller gives: a model or a Hash.
      #
      # @api private
      def from(value, at)
        return value if value.is_a?(self)
        return build(value, at) if value.is_a?(Hash)

        raise ArgumentError, "#{at} is #{Internal::Types.kind(value)}. Use a Hash or a #{self}."
      end

      # Makes the model from a reply.
      #
      # @api private
      def load(json, at)
        object = Internal::Types.expect(json, Hash, at)
        values = {} #: Hash[Symbol, untyped]
        fields.each do |name, field|
          place = "#{at}.#{field.wire}"
          if object.key?(field.wire)
            value = load_field(field, object[field.wire], place)
            # Sent again, this null would remove a value, and no caller asked for that.
            values[name] = value unless value.nil? && field.null
          elsif field.required
            raise Internal::Malformed, "#{place} is missing"
          end
        end
        allocate.tap { |model| model.__send__(:fill, values) }
      end

      # The name of a field, from the text that a caller gives.
      #
      # @api private
      def field_name(text, at)
        name = fields.keys.find { |known| known.name == text }
        return name if name

        renamed, = fields.find { |_, field| field.wire == text }
        hint = renamed ? "Use #{renamed}." : "It has #{fields.keys.join(', ')}."
        raise ArgumentError, "#{at} has no field #{text.inspect}. #{hint}"
      end

      private

      def build(hash, at)
        given = Internal::Types.members(hash, at).transform_keys { |name| field_name(name, at) }
        missing = fields.filter_map { |name, field| name if field.required && !given.key?(name) }
        return new(**given) if missing.empty?

        raise ArgumentError, "#{at}: missing keyword: :#{missing.join(', :')}"
      end

      def load_field(field, json, place)
        return field.type.load(json, place) unless json.nil?

        raise Internal::Malformed, "#{place} is null" if field.required && !field.nullable
      end
    end

    # Makes a model from its fields. The class of a request names them, and what each one takes.
    #
    # @param given the values of the fields by name. `Permit::UNSET` is the same as not given.
    # @raise [ArgumentError] if there is no such field, or a value cannot be sent
    def initialize(**given)
      values = {} #: Hash[Symbol, untyped]
      Internal::Types.members(given, short_name).each do |text, value|
        name = self.class.field_name(text, short_name)
        field = self.class.fields.fetch(name)
        at = "#{short_name}.#{name}"
        if UNSET.equal?(value)
          raise ArgumentError, "#{at} is missing." if field.required
        elsif value.nil?
          values[name] = nil unless left_out?(field, at)
        else
          values[name] = Internal::Types.refuse(field.type.cast(value, at), field.refuses, at)
        end
      end
      fill(values)
    end

    # Returns whether the caller or the reply gave the field, also if it is nil.
    #
    # @param name [Symbol, String] the name of the method that reads the field, such as `:email`
    # @return [Boolean]
    def key?(name) = @values.key?(name.to_sym)

    # Returns the fields that were given, by name. A model in it is a Hash too, and a {Secret} stays
    # one.
    #
    # @return [Hash{Symbol => Object}]
    def to_h = @values.transform_values { |value| plain(value) }

    # Returns the same as {#to_h} in the form of JSON: with the names of the API, a time as a text,
    # and a mark in place of a {Secret}. It has personal data, which {#inspect} hides.
    #
    # `JSON.generate` and `render json:` of Rails use it. The options `only` and `except` of Rails
    # do not work here. Take `as_json.slice('key', 'email')` instead.
    #
    # @return [Hash{String => Object}]
    def as_json(*)
      @values.to_h { |name, value| [self.class.fields.fetch(name).wire, json_of(value)] }
    end

    # @return [String] what {#as_json} returns, as a text. It has personal data.
    def to_json(*) = as_json.to_json(*)

    # Lets `case ... in { key: 'jane' }` read the fields that were given.
    #
    # @param _names [Array<Symbol>, nil] the names in the pattern. The result does not depend on
    #   them.
    # @return [Hash{Symbol => Object}] all fields that were given, by name
    def deconstruct_keys(_names) = @values

    # Returns a copy with other values.
    #
    # @param changes the fields to change. `Permit::UNSET` takes a field out.
    # @return [Model]
    # @raise [ArgumentError] if there is no such field, or a value cannot be sent
    def with(**changes)
      # A reply can have null where a caller cannot give nil.
      kept = @values.reject { |name, value| value.nil? && self.class.fields.fetch(name).null.nil? }
      self.class.new(**kept, **changes) #: self
    end

    # Returns whether the other object is of the same class and has the same values. A field that
    # was not given is not equal to nil.
    #
    # @param other [Object] any object. One of another class is never equal.
    # @return [Boolean]
    def ==(other)
      other.instance_of?(self.class) && @values == other.deconstruct_keys(nil)
    end

    # Returns the same as `==`, but 1 is not equal to 1.0. A Hash compares its keys with it.
    #
    # @param other [Object] any object. One of another class is never equal.
    # @return [Boolean]
    def eql?(other)
      other.instance_of?(self.class) && @values.eql?(other.deconstruct_keys(nil))
    end

    # @return [Integer] the same number for equal models
    def hash = [self.class, @values].hash

    # @return [String] the fields that were given, with a mark in place of credentials and personal
    #   data
    def inspect
      shown = @values.map do |name, value|
        hidden = self.class.fields.fetch(name).redacted && !value.nil?
        " #{name}=#{hidden ? '[REDACTED]' : value.inspect}"
      end
      "#<#{self.class}#{shown.join(',')}>"
    end
    alias to_s inspect

    # Returns the body of a request.
    #
    # @api private
    def dump
      json = {} #: Hash[String, json]
      self.class.fields.each do |name, field|
        value = @values[name]
        value = field.default if value.nil? && field.sends_default
        if !value.nil?
          json[field.wire] = field.type.dump(value)
        elsif null?(field, name)
          json[field.wire] = nil
        end
      end
      json
    end

    private

    def fill(values)
      @values = values.freeze
      freeze
    end

    def read(name)
      value = @values[name]
      value.nil? ? self.class.fields.fetch(name).default : value
    end

    def short_name = self.class.to_s.split('::').last

    # Whether nil counts as not given. It raises for a field where nil has no meaning.
    def left_out?(field, at)
      return field.null == :left_out unless [nil, :if_left_out].include?(field.null)

      raise ArgumentError, "#{at} is nil. #{field.required ? 'It needs a value.' : 'Leave it out.'}"
    end

    # Whether null is sent for a field that has no value.
    def null?(field, name)
      case field.null
      when :always, :if_left_out then true
      when :clears then @values.key?(name)
      else false
      end
    end

    def json_of(value)
      case value
      when Model, Secret, ProxyConfigSecret then value.as_json
      when Array then value.map { |item| json_of(item) }
      when Hash then value.transform_values { |item| json_of(item) }
      when Time then Internal::Types::TIME.dump(value)
      else value
      end
    end

    def plain(value)
      case value
      when Model then value.to_h
      when Array then value.map { |item| plain(item) }
      when Hash then value.transform_values { |item| plain(item) }
      else value
      end
    end
  end
end
