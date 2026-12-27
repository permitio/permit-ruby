# frozen_string_literal: true

if ENV['COVERAGE']
  require 'simplecov'
  SimpleCov.start
end

require 'permit-sdk'

# For the parts of the SDK that an application cannot name.
module InternalParts
  # `internal('Url')` is `Permit::Internal::Url`.
  def internal(name) = Permit.const_get("Internal::#{name}")
end

RSpec.configure do |config|
  config.include InternalParts
  config.disable_monkey_patching!
  config.raise_errors_for_deprecations!
  config.order = :random
  Kernel.srand config.seed

  config.expect_with(:rspec) { |expectations| expectations.syntax = :expect }
  config.mock_with(:rspec) { |mocks| mocks.verify_partial_doubles = true }
end
