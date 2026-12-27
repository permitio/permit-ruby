# frozen_string_literal: true

RSpec.describe Permit::Pages do
  let(:asked) { [] }

  # Pages with these items, the first one with the number 1.
  def pages(*contents, first: 1)
    described_class.new(first) do |number|
      asked << number
      Permit::Page.new(items: contents[number - 1] || [], page: number)
    end
  end

  it 'gives the items of all pages, and ends at the first empty one' do
    expect(pages(%w[a b], %w[c]).to_a).to eq(%w[a b c])
    expect(asked).to eq([1, 2, 3])
  end

  it 'asks for nothing before a loop, and for a page only when the loop gets there' do
    list = pages(%w[a b], %w[c])
    expect(asked).to eq([])

    expect(list.first(2)).to eq(%w[a b])
    expect(asked).to eq([1])
  end

  it 'starts at the number that it got, and again in each loop' do
    list = pages(%w[a], %w[b], first: 2)

    expect(list.to_a).to eq(%w[b])
    expect(list.to_a).to eq(%w[b])
    expect(asked).to eq([2, 3, 2, 3])
  end

  it 'works without a block, and lazily' do
    expect(pages(%w[a b], %w[c]).each.next).to eq('a')
    expect(pages(%w[a b], %w[c]).lazy.map(&:upcase).first(3)).to eq(%w[A B C])
  end

  it 'gives itself after a loop' do
    list = pages(%w[a])

    expect(list.each { |item| item }).to equal(list)
  end

  describe '#empty?' do
    it 'reads the first page, which is what `blank?` of Rails asks' do
      blank = ->(object) { object.respond_to?(:empty?) ? object.empty? : !object }

      expect([pages(%w[a b], %w[c]), pages].map(&blank)).to eq([false, true])
      expect(asked).to eq([1, 1])
    end

    it 'gives that page to the next loop, which does not read it again' do
      list = pages(%w[], %w[a b], %w[c], first: 2)

      expect([list.empty?, list.empty?]).to eq([false, false])
      expect(list.to_a).to eq(%w[a b c])
      expect(asked).to eq([2, 3, 4])
    end

    it 'gives it to one loop only, so that the one after it sees a list that changed' do
      list = pages(%w[a])
      list.empty?
      2.times { list.to_a }

      expect(asked).to eq([1, 2, 1, 2])
    end

    it 'raises the error of the page, and keeps nothing then' do
      replies = [-> { raise Permit::ConnectionError, 'lost' },
                 -> { Permit::Page.new(items: %w[a]) }, -> { Permit::Page.new(items: []) }]
      list = described_class.new(1) { replies.shift.call }

      expect { list.empty? }.to raise_error(Permit::ConnectionError, 'lost')
      expect(list.to_a).to eq(%w[a])
    end
  end

  it 'skips a page that comes twice, because new items moved it back' do
    expect(pages(%w[a b], %w[a b], %w[c d]).to_a).to eq(%w[a b c d])
  end

  it 'ends if a page comes a third time, because the server ignores the number' do
    list = described_class.new(1) do |number|
      asked << number
      Permit::Page.new(items: %w[a b], page: number)
    end

    expect(list.to_a).to eq(%w[a b])
    expect(asked).to eq([1, 2, 3])
  end

  it 'raises the error of a page after the items before it' do
    list = described_class.new(1) do |number|
      raise Permit::ConnectionError, 'lost' if number == 2

      Permit::Page.new(items: %w[a], page: number)
    end
    seen = []

    expect { list.each { |item| seen << item } }.to raise_error(Permit::ConnectionError, 'lost')
    expect(seen).to eq(%w[a])
  end

  it 'does not swallow a StopIteration of the block' do
    list = pages(%w[a])

    expect { list.each { |item| raise StopIteration if item == 'a' } }
      .to raise_error(StopIteration)
  end

  it 'prints no item, and asks for nothing to print' do
    expect(pages(%w[a]).inspect).to eq('#<Permit::Pages page=1>')
    expect(pages(%w[a]).to_s).to eq('#<Permit::Pages page=1>')
    expect(asked).to eq([])
  end
end
