# frozen_string_literal: true

module Permit
  # All items of a list. It is `Enumerable`, and asks for a page when a loop gets there, so a loop
  # that stops early does not read the rest.
  #
  # Each loop starts again at the first page. Each page is a call of its own, with its own time
  # limit, and can raise a {Permit::Error}. If the list changes during a loop, the loop can miss an
  # item or give it twice.
  #
  # Ask `any?` or `none?` whether there are items, which reads one page. This object is true in an
  # `if`, also without items, and `present?` of Rails is true for it.
  class Pages
    include Enumerable

    # @api private
    def initialize(first, &load)
      @first = first
      @load = load
      freeze
    end

    # Gives each item of all pages, up to the first page without items.
    #
    # @yieldparam item [Object]
    # @return [Pages, Enumerator] itself, or an Enumerator without a block
    # @raise [Permit::Error] if a page cannot be read
    def each(&block)
      return enum_for(:each) unless block

      number = @first
      last = nil #: Array[untyped]?
      repeated = false
      until (items = @load.call(number).items).empty?
        # New items can move a page back, so one page can come twice. If it comes a third time, the
        # server ignores the number of the page.
        if items != last
          items.each(&block)
          last = items
          repeated = false
        elsif repeated
          break
        else
          repeated = true
        end
        number += 1
      end
      self
    end

    # @return [String] the number of the first page, without the items
    def inspect = "#<Permit::Pages page=#{@first}>"
    alias to_s inspect
  end
end
