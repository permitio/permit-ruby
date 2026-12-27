# frozen_string_literal: true

require_relative 'lib/permit/version'

Gem::Specification.new do |spec|
  spec.name = 'permit-sdk'
  spec.version = Permit::VERSION
  spec.authors = ['Permit.io, Ltd.']
  spec.email = ['support@permit.io']
  spec.summary = 'Permit.io server SDK for Ruby'
  spec.homepage = 'https://permit.io'
  spec.license = 'Apache-2.0'
  spec.required_ruby_version = '>= 3.3'
  spec.metadata = {
    'source_code_uri' => 'https://github.com/permitio/permit-ruby',
    'changelog_uri' => 'https://github.com/permitio/permit-ruby/blob/main/CHANGELOG.md',
    'documentation_uri' => 'https://permitio.github.io/permit-ruby/',
    'bug_tracker_uri' => 'https://github.com/permitio/permit-ruby/issues',
    'allowed_push_host' => 'https://rubygems.org',
    'rubygems_mfa_required' => 'true'
  }
  spec.files = Dir.glob(%w[lib/**/*.rb sig/**/*.rbs sig/manifest.yaml], base: __dir__) +
               %w[CHANGELOG.md LICENSE README.md]

  spec.add_dependency 'json', '>= 2.21.2', '< 4'
end
