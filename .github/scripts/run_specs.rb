# frozen_string_literal: true

require 'coverage'
require 'json'
require 'rspec/core'

temp = ENV.fetch('RUNNER_TEMP')
Coverage.start(lines: true)
status = RSpec::Core::Runner.run(%W[--format progress --format json --out #{temp}/specs.json spec])
result = Coverage.result.filter_map do |path, data|
  next unless path.start_with?("#{Dir.pwd}/lib/")

  [path.delete_prefix("#{Dir.pwd}/"), data.fetch(:lines)]
end
File.write("#{temp}/coverage.json", JSON.generate(result.to_h))
exit status
