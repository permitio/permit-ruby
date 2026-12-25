# frozen_string_literal: true

# A report without files reaches every percentage, so this many lines have to be in it. Raise the
# number when the SDK grows.
expected_lines = 2_400

# The limits hold for all specs together, so only `COVERAGE=1 bundle exec rspec` measures.
SimpleCov.configure do
  cover 'lib/**/*.rb'
  skip 'lib/permit/generated/'
  skip 'lib/permit/version.rb' # Bundler reads it for the gemspec before anything is measured.
  coverage :line, minimum: 95
  coverage :branch, minimum: 90

  at_exit do
    SimpleCov.result.format!
    lines = SimpleCov.result.total_lines
    abort "Only #{lines} lines are in the coverage report." if lines < expected_lines
  end
end
