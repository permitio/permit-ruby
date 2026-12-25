# frozen_string_literal: true

# Load this file before RSpec, and each call to the SDK checks its result against sig/:
#
#     bundle exec ruby -r ./.github/scripts/return_types.rb -S rspec --tag ~unhooked
#
# The tag `unhooked` leaves out the examples that cannot work while the methods have these hooks.

require 'rbs'
require 'rbs/test'
require 'yaml'

# Checks what the SDK returns and what it gives to a block. It does not check the arguments, because
# many examples pass a wrong type on purpose.
module ReturnTypes
  def args(*, type_error:, **)
    super if type_error == RBS::Test::Errors::BlockArgumentTypeError
  end
end
RBS::Test::TypeCheck.prepend(ReturnTypes)

libraries = YAML.load_file('sig/manifest.yaml')['dependencies'].map { |library| library['name'] }
ENV['RBS_TEST_OPT'] = ['-I', 'sig', *libraries.flat_map { |name| ['-r', name] }].join(' ')
ENV['RBS_TEST_TARGET'] = 'Permit::*'
ENV['RBS_TEST_LOGLEVEL'] = 'error'
ENV['RBS_TEST_DOUBLE_SUITE'] = 'rspec'
require 'rbs/test/setup'
