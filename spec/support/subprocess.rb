# frozen_string_literal: true

require 'open3'

# For examples that need a process in which nothing else is loaded.
module Subprocess
  LIB = File.expand_path('../../lib', __dir__)

  # Runs Ruby code with warnings, and returns what it printed. Fails if the process fails.
  def run_ruby(code, env: {}) = run_program('-e', code, env: env)

  # The same for a file with its arguments. `env` has more variables for the process. Only the
  # process of the specs measures the coverage.
  def run_program(*, env: {})
    variables = { 'COVERAGE' => nil, **env }
    output, status = Open3.capture2e(variables, RbConfig.ruby, '-w', '-I', LIB, *)
    raise "ruby failed: #{output}" unless status.success?

    output
  end
end
