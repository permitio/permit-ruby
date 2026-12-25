# frozen_string_literal: true

module ErrorHelpers
  # Everything that an application can print, log or store of an error.
  def everything_in(error)
    "#{error.full_message(highlight: false)} #{error.inspect} #{Marshal.dump(error)}"
      .b.force_encoding(Encoding::UTF_8).scrub
  end

  # The error that the block raises.
  def error_of
    yield
    raise 'nothing was raised'
  rescue Permit::Error, Permit::StateError, ArgumentError => e
    e
  end
end
