# frozen_string_literal: true

require_relative 'permit/version'
require_relative 'permit/unset'
require_relative 'permit/errors'
require_relative 'permit/internal/quiet'
require_relative 'permit/internal/json'
require_relative 'permit/internal/types'
require_relative 'permit/internal/field'
require_relative 'permit/internal/param'
require_relative 'permit/internal/route'
require_relative 'permit/internal/url'
require_relative 'permit/internal/filters'
require_relative 'permit/secret'
require_relative 'permit/proxy_config_secret'
require_relative 'permit/model'
require_relative 'permit/page'
require_relative 'permit/pages'

# The Permit.io SDK for Ruby.
module Permit
  # The parts behind the public classes. They can change in any version.
  #
  # @api private
  module Internal
  end
  private_constant :Internal
end
