# frozen_string_literal: true

module Permit
  # All items of a list. It is `Enumerable`, and asks for a page when a loop gets there, so a loop
  # that stops early does not read the rest.
  #
  # Each loop starts again at the first page. Each page is a call of its own, with its own time
  # limit, and can raise a {Permit::Error}. If the list changes during a loop, the loop can miss an
  # item or give it twice.
  #
  # Ask {#empty?} whether there are items. `present?` and `blank?` of Rails ask that too. This
  # object is true in an `if`, also without items.
  class Pages
    include Enumerable

    # @api private
    def initialize(first, &load)
      @first = first
      @load = load
      # The first page after `empty?`, until a loop takes it.
      @kept = []
      freeze
    end

    # Gives each item of all pages, up to the first page without items.
    #
    # @yieldparam item [Object] the next item, such as a {Models::UserRead}
    # @return [Pages, Enumerator] itself, or an Enumerator without a block
    # @raise [Permit::Error] if a page cannot be read
    def each(&block)
      return enum_for(:each) unless block

      number = @first
      page = @kept.shift || @load.call(number)
      last = nil #: Array[untyped]?
      repeated = false
      until (items = page.items).empty?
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
        page = @load.call(number)
      end
      self
    end

    # Whether there are no items. It reads the first page, and the next loop starts with that page
    # and does not read it again.
    #
    # @return [Boolean]
    # @raise [Permit::Error] if the page cannot be read
    def empty?
      page = @kept.first || @load.call(@first)
      @kept.replace([page])
      page.empty?
    end

    # @return [String] the number of the first page, without the items
    def inspect = "#<Permit::Pages page=#{@first}>"
    alias to_s inspect
  end
end
