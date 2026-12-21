# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name = 'permit-sdk'
  spec.version = '0.0.4'
  spec.authors = ['Permit.io, Ltd.']
  spec.email = ['support@permit.io']
  spec.summary = 'Permit.io server SDK for Ruby'
  spec.homepage = 'https://permit.io'
  spec.license = 'Apache-2.0'
  spec.required_ruby_version = '>= 3.3.14'
  spec.metadata = {
    'source_code_uri' => 'https://github.com/permitio/permit-ruby',
    'bug_tracker_uri' => 'https://github.com/permitio/permit-ruby/issues',
    'allowed_push_host' => 'https://rubygems.org',
    'rubygems_mfa_required' => 'true'
  }
  spec.files = Dir['lib/**/*.rb'] + %w[LICENSE README.md]

  spec.add_dependency 'cgi', '>= 0.5.2', '< 1'
  spec.add_dependency 'date', '>= 3.7.1', '< 4'
  spec.add_dependency 'json', '>= 3.3.1', '< 4'
  spec.add_dependency 'logger', '>= 1.7.0', '< 2'
  spec.add_dependency 'net-http', '>= 0.11.1', '< 1'
  spec.add_dependency 'tempfile', '>= 0.3.2', '< 1'
  spec.add_dependency 'time', '>= 0.5.0', '< 1'
  spec.add_dependency 'typhoeus', '>= 1.8.0', '< 2'
  spec.add_dependency 'uri', '>= 1.1.4', '< 2'
end
