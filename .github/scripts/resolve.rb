# frozen_string_literal: true

# Render a temporary consumer Gemfile. Tests also need the SDK's development tools.
resolution, mode = ARGV
abort 'Expected lowest-direct or highest' unless %w[lowest-direct highest].include?(resolution)

spec = Gem::Specification.load('permit-sdk.gemspec')
if mode == 'test'
  puts "eval_gemfile #{File.expand_path('Gemfile').dump}"
else
  puts "source 'https://rubygems.org'"
  puts "gem #{spec.name.dump}, path: #{Dir.pwd.dump}"
end
exit if resolution == 'highest'

floors = %w[>= ~> =]
spec.runtime_dependencies.each do |dependency|
  minimum = dependency.requirement.requirements.filter_map do |operator, version|
    version if floors.include?(operator)
  end.max
  abort "Missing runtime floor for #{dependency.name}" unless minimum

  puts "gem #{dependency.name.dump}, '#{minimum}'"
end
