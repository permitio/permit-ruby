# frozen_string_literal: true

require 'support/cases'

RSpec.describe 'The shared wire cases' do
  Cases.picked.each do |test|
    it test.id do
      pending test.skipped if test.skipped

      expect(Cases.problems(test)).to eq([])
    end
  end
end
