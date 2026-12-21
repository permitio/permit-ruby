# frozen_string_literal: true

require 'permit-sdk'

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.mock_with(:rspec) { |mocks| mocks.verify_partial_doubles = true }
  config.order = :random
  config.raise_errors_for_deprecations!
end
