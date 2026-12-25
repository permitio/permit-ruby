# frozen_string_literal: true

require 'support/cases'

RSpec.describe 'The shared wire cases' do
  Cases.picked.each do |test|
    it "#{test.id}#{', which sends it without the null' if test.null_left_out?}" do
      expect(Cases.problems(test)).to eq([])
    end
  end
end
