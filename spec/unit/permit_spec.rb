# frozen_string_literal: true

require 'support/subprocess'

RSpec.describe 'Permit' do
  include Subprocess

  %w[permit-sdk permit].each do |file|
    it "loads with require '#{file}', and Ruby warns about nothing" do
      expect(run_ruby("require '#{file}'; print Permit::VERSION")).to eq(Permit::VERSION)
    end
  end

  it 'defines nothing at the top level but the module Permit' do
    output = run_ruby(<<~RUBY)
      require 'permit-sdk'
      ours = ->(place) { place&.first&.include?('/lib/permit') }
      names = Object.constants.select { |name| ours.call(Object.const_source_location(name)) }
      names += Object.private_instance_methods.select do |name|
        ours.call(Object.instance_method(name).source_location)
      end
      print names.inspect
    RUBY

    expect(output).to eq('[:Permit]')
  end

  it 'keeps its internal parts out of the reach of an application' do
    expect { Permit::Internal }.to raise_error(NameError, /private constant/)
  end
end
