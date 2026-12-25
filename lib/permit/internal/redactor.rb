# frozen_string_literal: true

require_relative 'quiet'

module Permit
  module Internal
    # Takes credentials out of texts that come from a reply, an exception or the environment. It
    # finds a credential as it is, inside a JSON text and percent-encoded, and no copy that was
    # changed in another way.
    class Redactor
      include Quiet

      HIDDEN = '[REDACTED]'
      CUT = '...'
      # The longest text, in characters.
      MAX_TEXT = 1024
      # About the most characters of JSON data, and its most levels.
      MAX_JSON = 64_000
      MAX_DEPTH = 50
      # A shorter key is a placeholder, and replacing it would garble other texts.
      MIN_SECRET = 8

      KEY = /permit_key_[A-Za-z0-9_-]+/
      # What follows `Authorization:` or `Bearer `. The lookahead leaves the bracket of a mark that
      # is there already to the last part, which replaces the mark.
      AUTHORIZATION = /
        (?: (?<name> authorization["']?\s*[:=]\s*[\["']*(?!REDACTED\]) )
            (?: (?:bearer|basic|token|api-?key)\s+ )?
          | (?<scheme> \bbearer\s+ ) (?: (?:bearer|basic)\s+ )? )
        [^\s"',;]+
      /xi
      AUTHORIZATION_NAME = /authorization[^\p{L}\p{N}]*\z/i
      LINE_BREAKS = /[[:cntrl:]\u2028\u2029]+/
      # What stands in front of a credential in many headers.
      SCHEME = /\A\s*(?:bearer|basic|token)\s+(?=\S)/i

      # The texts of `secrets` that are too long to be a placeholder or an ordinary short text.
      def self.long(secrets) = secrets.select { |secret| secret.length >= MIN_SECRET }

      # The texts of `secrets`, and those with a scheme, such as `Bearer x`, also without it.
      def self.with_bare(secrets)
        secrets + secrets.grep(SCHEME).map { |secret| secret.sub(SCHEME, '').strip }
      end

      def initialize(secrets)
        @secrets = pattern(secrets)
      end

      # Returns a text on one line, without credentials, and not longer than {MAX_TEXT}.
      def clean(text)
        # The lines come together first, which can make a credential whole that a server wrapped.
        # The cut comes last, so that it cannot leave a part of one.
        line = redact(one_line(text)).strip
        line.length > MAX_TEXT ? "#{line[0, MAX_TEXT - CUT.length]}#{CUT}" : line
      end

      # Returns a frozen copy of JSON data in which each text and each name is clean. If it is too
      # large, the last entries are missing.
      def clean_json(value)
        copy(value, 0, [MAX_JSON])
      end

      private

      def one_line(text)
        text = String.new(text, encoding: Encoding::UTF_8).scrub
        text.gsub(LINE_BREAKS, ' ')
      end

      def redact(text)
        secrets = @secrets
        text = text.gsub(secrets, HIDDEN) if secrets
        text.gsub(KEY, HIDDEN).gsub(AUTHORIZATION, "\\k<name>\\k<scheme>#{HIDDEN}")
      end

      def pattern(secrets)
        forms = secrets.flat_map do |secret|
          [secret, Json.write(secret)[1..-2].to_s, Url.encode(secret), one_line(secret)]
        end
        forms = forms.reject { |form| form.strip.empty? }.uniq
        # The longest comes first, so that nothing is left of a secret that has another one in it.
        Regexp.union(forms.sort_by { |form| -form.length }) unless forms.empty?
      end

      # `left` has the number of characters that still fit.
      def copy(value, depth, left)
        left[0] -= 2
        case value
        when String
          text = clean(value).freeze
          left[0] -= text.length
          text
        when Integer, Float then number(value, left)
        when Hash then depth == MAX_DEPTH ? CUT : object(value, depth + 1, left)
        when Array then depth == MAX_DEPTH ? CUT : list(value, depth + 1, left)
        else value
        end
      end

      def number(value, left)
        text = value.to_s
        left[0] -= text.length
        # The text of 1234567 * 10**20 is 1.234567e+26, which would hide the digits.
        mantissa, exponent = text.split('e')
        digits = mantissa.to_s.delete('.').ljust(exponent.to_i + 1, '0')
        [text, digits].all? { |form| redact(form) == form } ? value : HIDDEN
      end

      def object(members, depth, left)
        found = {} #: Hash[String, untyped]
        members.each do |name, value|
          break if left[0].negative?

          shown = clean(name).freeze
          left[0] -= shown.length
          # In a text the name and the value stand together, and `redact` finds them itself.
          hidden = AUTHORIZATION_NAME.match?(name)
          found[shown] = hidden ? HIDDEN : copy(value, depth, left)
        end
        found.freeze
      end

      def list(items, depth, left)
        found = [] #: Array[untyped]
        items.each do |item|
          item = copy(item, depth, left)
          break if left[0].negative?

          found << item
        end
        found.freeze
      end
    end
  end
end
