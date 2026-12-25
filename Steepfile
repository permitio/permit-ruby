# frozen_string_literal: true

require 'yaml'

target :lib do
  check 'lib'
  signature 'sig'
  library(*YAML.load_file('sig/manifest.yaml')['dependencies'].map { |library| library['name'] })

  configure_code_diagnostics(Steep::Diagnostic::Ruby.strict)
end
