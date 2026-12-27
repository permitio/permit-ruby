# frozen_string_literal: true

require_relative 'permit/version'
require_relative 'permit/unset'
require_relative 'permit/errors'
require_relative 'permit/internal/quiet'
require_relative 'permit/internal/deadline'
require_relative 'permit/internal/resend'
require_relative 'permit/internal/retry_after'
require_relative 'permit/internal/connections'
require_relative 'permit/internal/gate'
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
require_relative 'permit/user'
require_relative 'permit/resource'
require_relative 'permit/check_request'
require_relative 'permit/auth_zen_subject'
require_relative 'permit/auth_zen_resource'
require_relative 'permit/auth_zen_evaluation'
require_relative 'permit/auth_zen_decision'
require_relative 'permit/generated/models'
require_relative 'permit/generated/routes'
require_relative 'permit/scope'
require_relative 'permit/user_sync_result'
require_relative 'permit/internal/endpoint'
require_relative 'permit/internal/call'
require_relative 'permit/internal/redactor'
require_relative 'permit/internal/error_body'
require_relative 'permit/internal/failures'
require_relative 'permit/internal/log'
require_relative 'permit/internal/scope_source'
require_relative 'permit/internal/caller'
require_relative 'permit/internal/facts'
require_relative 'permit/internal/config'
require_relative 'permit/internal/core'
require_relative 'permit/internal/decisions'
require_relative 'permit/internal/service'
require_relative 'permit/services'
require_relative 'permit/checks'
require_relative 'permit/client'

# The Permit.io SDK for Ruby.
module Permit
  # The parts behind the public classes. They can change in any version.
  #
  # @api private
  module Internal
  end
  private_constant :Internal
end
