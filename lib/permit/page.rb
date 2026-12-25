# frozen_string_literal: true

module Permit
  # One page of a list. It is `Enumerable` over its items.
  #
  # Ask {#empty?} whether it has items. `present?` and `blank?` of Rails ask that too. A page is an
  # object, so it is true in an `if`, also without items.
  class Page
    include Enumerable

    # @return [Array] the items in the order of the API. A page after the last one has none.
    attr_reader :items

    # @return [Integer] the number of this page, from 1
    attr_reader :page

    # @return [Integer, nil] how many items all pages have, or nil if the API does not say it
    attr_reader :total_count

    # @return [Integer, nil] how many pages there are, or nil if the API does not say it
    attr_reader :page_count

    # @param items [Array]
    # @param page [Integer]
    # @param total_count [Integer, nil]
    # @param page_count [Integer, nil]
    def initialize(items:, page: 1, total_count: nil, page_count: nil)
      @items = items.dup.freeze
      @page = page
      @total_count = total_count
      @page_count = page_count
      freeze
    end

    # Gives each item of this page. It reads no other page.
    #
    # @yieldparam item [Object]
    # @return [Page, Enumerator] itself, or an Enumerator without a block
    def each(&block)
      return @items.each unless block

      @items.each(&block)
      self
    end

    # @return [Boolean] whether the page has no items
    def empty? = @items.empty?

    # @return [String] the number of the page and how many items it has, without the items
    def inspect = "#<Permit::Page page=#{@page} items=#{@items.size}>"
    alias to_s inspect
  end
end
