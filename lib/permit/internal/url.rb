# frozen_string_literal: true

module Permit
  module Internal
    # The one place that puts keys and filters into a URL.
    module Url
      # The PDP container reads these as a part of the URL, also when they are encoded.
      REFUSED_BY_CONTAINER = /[\\?#]|%\h\h|;\z/
      DOTS = %w[. ..].freeze

      class << self
        # Fills the braces of a template: `/users/{user_id}` with `{ user_id: 'jane' }`.
        def path(template, keys, container: false)
          template.gsub(/\{(\w+)\}/) do
            name = Regexp.last_match(1).to_s
            encode(key(keys.fetch(name.to_sym), name, container: container))
          end
        end

        # Returns a text that can be one segment of a path. The message of an error does not have
        # the text, which can be an e-mail address.
        def key(value, name, container: false)
          text = Types.refuse(Types.text(value, name), [:blank], name)
          raise ArgumentError, "#{name} holds a slash." if text.include?('/')
          raise ArgumentError, "#{name} holds a control character." if text.match?(/[[:cntrl:]]/)
          if text.split('\\').intersect?(DOTS)
            raise ArgumentError, "#{name} is or holds a part that is only '.' or '..'."
          elsif container && text.match?(REFUSED_BY_CONTAINER)
            raise ArgumentError, "#{name} holds \\, ?, #, an escape such as %2F, or ends with ;. " \
                                 'A PDP can take it for another key.'
          end

          text
        end

        # The query with its question mark, or an empty text. A list gives its name several times.
        def query(pairs)
          parts = pairs.flat_map do |name, value|
            texts = value.is_a?(Array) ? value : [value]
            texts.map { |text| "#{encode(name)}=#{encode(text)}" }
          end
          parts.empty? ? '' : "?#{parts.join('&')}"
        end

        # Encodes every byte but letters, digits and `-._~`. The methods of `URI` keep `*`, encode
        # `~`, or write a space as `+`.
        def encode(text)
          text.b.gsub(/[^A-Za-z0-9\-._~]/n) { |byte| format('%%%02X', byte.ord) }
              .force_encoding(Encoding::US_ASCII)
        end
      end
    end
  end
end
