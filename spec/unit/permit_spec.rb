# frozen_string_literal: true

require 'open3'

RSpec.describe 'Permit' do
  # The process of the specs has loaded much more than the SDK, so these examples start their own.
  def run_ruby(code)
    lib = File.expand_path('../../lib', __dir__)
    output, status = Open3.capture2e(RbConfig.ruby, '-w', '-I', lib, '-e', code)
    raise "ruby failed: #{output}" unless status.success?

    output
  end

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
