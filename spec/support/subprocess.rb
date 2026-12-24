# frozen_string_literal: true

require 'open3'

# For examples that need a process in which nothing else is loaded.
module Subprocess
  LIB = File.expand_path('../../lib', __dir__)

  # Runs Ruby code with warnings, and returns what it printed. Fails if the process fails.
  def run_ruby(code)
    output, status = Open3.capture2e(RbConfig.ruby, '-w', '-I', LIB, '-e', code)
    raise "ruby failed: #{output}" unless status.success?

    output
  end
end
