# frozen_string_literal: true

require 'rspec/core/rake_task'
require 'rubocop/rake_task'
require 'yaml'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

desc 'Check the types in sig/, and lib/ against them'
task :types do
  libraries = YAML.load_file('sig/manifest.yaml')['dependencies'].map { |library| library['name'] }
  sh 'rbs', '-I', 'sig', *libraries.flat_map { |name| ['-r', name] }, 'validate'
  sh 'steep', 'check'
end

desc 'Write the site to doc/, and fail if a public name has no text or a link is broken'
task :doc do
  sh 'yard', 'doc', '--no-stats'
  report = `yard stats --use-cache --list-undoc`
  abort report unless report.include?('100.00% documented')
  ruby 'scripts/guide_links.rb'
end

desc 'Check the spec kit and its emitter, and that the generated files are current'
task :kit do
  sh 'python3', '-B', 'api-specs/kit.py', 'check'
  sh 'python3', '-B', '-m', 'unittest', 'discover', '--failfast',
     '-s', 'api-specs/emitter_tests', '-t', 'api-specs'
  sh 'python3', '-B', 'api-specs/kit.py', 'models', '--check'
end

task default: %i[rubocop types kit spec doc]
