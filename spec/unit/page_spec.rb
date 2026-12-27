# frozen_string_literal: true

require 'pp'

RSpec.describe Permit::Page do
  subject(:page) { described_class.new(items: %w[a b], page: 2, total_count: 5, page_count: 3) }

  it 'has the items and the numbers' do
    expect(page).to have_attributes(items: %w[a b], page: 2, total_count: 5, page_count: 3)
  end

  it 'does not know the counts if the API gives none' do
    expect(described_class.new(items: [])).to have_attributes(page: 1, total_count: nil,
                                                              page_count: nil)
  end

  it 'is Enumerable over its items' do
    expect(page.map(&:upcase)).to eq(%w[A B])
    expect(page.each.next).to eq('a')
    expect(page.each { |item| item }).to equal(page)
  end

  it 'is empty without items, which is what `blank?` of Rails asks' do
    blank = ->(object) { object.respond_to?(:empty?) ? object.empty? : !object }

    expect([page, described_class.new(items: [])].map(&blank)).to eq([false, true])
  end

  it 'cannot change, and leaves the Array of the caller alone' do
    items = ['a']
    page = described_class.new(items: items)
    items << 'b'

    expect(page.items).to eq(['a']).and be_frozen
    expect(page).to be_frozen
  end

  it 'prints no item' do
    expect(page.inspect).to eq('#<Permit::Page page=2 items=2>')
    expect(page.to_s).to eq(page.inspect)
    expect(PP.pp(page, +'')).to eq("#{page.inspect}\n")
  end
end
