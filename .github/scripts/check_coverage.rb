# frozen_string_literal: true

require 'English'
require 'json'

# Compare handwritten SDK code to the first parent of GitHub's PR merge commit.
module Changes
  module_function

  def line_numbers(hunk)
    first = hunk[1].to_i
    (first...(first + (hunk[2] || 1).to_i)).to_a
  end

  def additions(diff)
    added = Hash.new { |hash, path| hash[path] = [] }
    path = nil
    diff.each_line do |line|
      path = line.delete_prefix('+++ ').strip if line.start_with?('+++ ')
      hunk = line.match(/^@@ -[\d,]+ \+(\d+)(?:,(\d+))? @@/)
      next unless hunk && path&.end_with?('.rb')

      added[path].concat(line_numbers(hunk))
    end
    added
  end

  def report_api(diff)
    signatures = diff.scan(/^([+-])\s*((?:class|module|def|attr_\w+)\s+.*)$/)
    added = signatures.filter_map { |marker, method| method if marker == '+' }
    removed = signatures.filter_map { |marker, method| method if marker == '-' }
    puts "New declarations: #{added - removed}"
    return if (removed - added).empty?

    puts "::warning::Potentially breaking changes to declarations: #{removed - added}"
  end

  def executed_lines(diff, coverage)
    additions(diff).flat_map do |path, lines|
      counts = coverage.fetch(path) { abort "No coverage recorded for #{path}" }
      lines.filter_map { |number| counts.fetch(number - 1) }
    end
  end

  def check(diff, coverage)
    abort 'No coverage data' if coverage.empty?

    hits = executed_lines(diff, coverage)
    covered = hits.count(&:positive?)
    puts "Changed statements covered: #{covered} of #{hits.size}."
    abort 'Changed statement coverage must be at least 80%.' if covered * 100 < 80 * hits.size
  end
end

diff = IO.popen(%w[git diff --no-prefix --no-renames -U0 HEAD^1 HEAD --
                   lib :(exclude)lib/openapi_client.rb :(exclude)lib/openapi_client], &:read)
abort 'Could not compare changes with the PR base' unless $CHILD_STATUS.success?

Changes.report_api(diff)
Changes.check(diff, JSON.parse(File.read("#{ENV.fetch('RUNNER_TEMP')}/coverage.json")))
