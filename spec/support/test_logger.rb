# frozen_string_literal: true

# What the SDK needs of a logger, without the gem `logger`. It keeps the lines, or raises at each.
class TestLogger
  attr_reader :lines

  def initialize(debug: true, failure: nil)
    @debug = debug
    @failure = failure
    @lines = []
  end

  def debug? = @debug

  def debug(text) = add("debug #{text}")

  def warn(text) = add("warn #{text}")

  private

  def add(line)
    raise @failure if @failure

    @lines << line
  end
end
