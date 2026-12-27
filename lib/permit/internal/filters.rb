# frozen_string_literal: true

module Permit
  module Internal
    # Turns the filters of a caller into a query.
    module Filters
      # The API writes a whole decimal below this with `.0`, and others without.
      FIRST_WITHOUT_FRACTION = 1e16

      class << self
        # The filters that the caller gave, by the rules of the route. `values` has them by keyword.
        # Returns a Hash of the name in the request to a text, or to a list of texts.
        def query(route, values)
          given = values.reject { |_, value| UNSET.equal?(value) }
          given.filter_map do |name, value|
            param = route.filters.fetch(name)
            text = filter(param, value, name.to_s)
            [param.wire || name.to_s, text] if text
          end.to_h
        end

        # The filters by attribute, which have any names. The API compares texts, so each value is
        # written as the API writes it.
        def attributes(values)
          return {} if UNSET.equal?(values)

          refuse_nothing(values, 'attributes')
          unless values.is_a?(Hash)
            raise ArgumentError, "attributes is #{Types.kind(values)}. Use a Hash."
          end

          Types.members(values, 'attributes').to_h do |name, value|
            Types.refuse(name, [:blank], 'a name in attributes')
            ["attr_#{name}", attribute(value)]
          end
        end

        # A number or a size of a page, or nil.
        def size(name, value)
          return value if value.nil? || (value.is_a?(Integer) && value.positive?)

          shown = value.is_a?(Integer) ? value : Types.kind(value)
          raise ArgumentError, "#{name} is #{shown}. Use an Integer from 1."
        end

        # A number of seconds as the API reads it: no exponent, and no zeros at the end.
        def seconds(value) = decimal(value.to_f.round(9).to_f).delete_suffix('.0')

        private

        def filter(param, value, name)
          return param.type.cast(value, name) ? 'true' : nil if param.switch

          refuse_nothing(value, name)
          return written(param, value, name) unless param.repeated && value.is_a?(Array)

          value.map.with_index { |item, i| written(param, item, "#{name}[#{i}]") }
        end

        # nil and an empty list often come from a lookup that found nothing.
        def refuse_nothing(value, name)
          empty = (value.is_a?(Array) || value.is_a?(Hash)) && value.empty?
          return unless value.nil? || empty

          raise ArgumentError, "#{name} is #{empty ? 'empty' : 'nil'}, which would list " \
                               'everything. Leave it out.'
        end

        def written(param, value, name)
          text = param.type.cast(value, name).to_s
          param.filled ? Types.refuse(text, [:blank], name) : text
        end

        def attribute(value)
          case value
          when true, false, Integer then value.to_s
          when Float
            unless value.finite?
              raise ArgumentError, "attributes holds #{value}, which the API does not have."
            end

            decimal(value)
          when String, Symbol then Types.text(value, 'a value in attributes')
          else
            raise ArgumentError, "attributes holds #{Types.kind(value)}. Use text, a number, " \
                                 'true or false.'
          end
        end

        # The fewest digits that give the number again, never with an exponent.
        def decimal(number)
          digits, _, exponent = number.abs.to_s.partition('e')
          whole, _, fraction = digits.partition('.')
          fraction = '' if fraction == '0'
          places = fraction.length - exponent.to_i
          text = if places.positive?
                   "#{whole}#{fraction}".rjust(places + 1, '0').insert(-places - 1, '.')
                 else
                   "#{whole}#{fraction}#{'0' * -places}"
                 end
          text += '.0' if places <= 0 && number.abs < FIRST_WITHOUT_FRACTION
          number.negative? ? "-#{text}" : text
        end
      end
    end
  end
end
