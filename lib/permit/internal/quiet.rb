# frozen_string_literal: true

module Permit
  module Internal
    # For objects that can hold a credential or personal data. They print their class alone.
    module Quiet
      def inspect = "#<#{self.class}>"
      alias to_s inspect

      def pretty_print(printer) = printer.text(inspect)
    end
  end
end
