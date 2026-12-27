# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    ErrorBody = Data.define(:id, :title, :code, :message, :fields, :info) { include Quiet }

    # What an error reply says, as the server wrote it. Each text has to be cleaned before anybody
    # sees it.
    class ErrorBody
      def initialize(id: nil, title: nil, code: nil, message: nil, fields: [], info: nil)
        super
      end

      class << self
        # Reads the forms in which the API and the PDP describe an error. Never raises. A body that
        # is no JSON object, such as the page of a gateway, says nothing. Neither does a known field
        # of another type.
        def parse(body)
          body = String.new(body, encoding: Encoding::UTF_8).scrub
          json = Json.read_loosely(body)
          return new unless json.is_a?(Hash)

          message, fields = detail(json['detail'])
          info = json['additional_info']
          _, reports = detail(info.is_a?(Hash) ? info : nil)
          new(id: text(json['id']), title: text(json['title']), code: text(json['error_code']),
              message: text(json['message']) || message,
              fields: reports.empty? ? fields : reports, info: info && additional_info(body))
        rescue Malformed
          new
        end

        private

        # Reads the value by itself, so that one that is not valid does not lose the other fields.
        def additional_info(body)
          json = Json.read(body)
          json['additional_info'] if json.is_a?(Hash)
        rescue Malformed
          nil
        end

        def text(value) = value.is_a?(String) && !value.empty? ? value : nil

        # Returns the message and the fields of a `detail`: a text, a list of fields, or an object
        # such as `{"error": "why"}` or `{"errors": {"error-0": {...}}}`.
        def detail(value)
          case value
          when String then [text(value), []]
          when Array then [nil, fields(value)]
          when Hash
            # Other names can repeat what the caller sent, such as `token`.
            parts = value.values_at('error', 'errors', 'reports')
            [parts.filter_map { |part| text(part) }.last, parts.flat_map { |part| named(part) }]
          else [nil, []]
          end
        end

        def named(part)
          case part
          when Array then fields(part)
          when Hash then fields(part.select { |name, _| name.start_with?('error-') }.values)
          else []
          end
        end

        # `input` of a field repeats what the caller sent, so it is not read.
        def fields(rows)
          rows.filter_map do |row|
            next unless row.is_a?(Hash)

            message = text(row['msg']) || text(row['message']) or next
            FieldError.new(location: location(row), message: message,
                           type: text(row['type']) || text(row['code']))
          end
        end

        def location(row)
          reference = text(row['reference'])
          return reference if reference

          place = row['loc'] || row['location']
          return '' unless place.is_a?(Array)

          place.select { |part| part.is_a?(String) || part.is_a?(Integer) }.join('.')
        end
      end
    end
  end
end
