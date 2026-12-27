# frozen_string_literal: true

require_relative '../../scripts/api_snapshot'

# The samples in the comments of lib/, which the site shows as code.
module CommentSamples
  # Lines that are indented by four spaces.
  CODE = /(?:^ {4}.*(?:\n+|\z))+/

  # The code by the name of the class or method that it is about, such as
  # `Permit::Services::Users#sync`. Reading the library takes a second, so it is done once.
  def self.all = @all ||= read

  def self.read
    YARD::Registry.clear
    YARD.parse(ApiSnapshot::LIBRARY)
    found = YARD::Registry.all.to_h { |object| [object.path, object.docstring.to_s.scan(CODE)] }
    found.reject { |_, blocks| blocks.empty? }
         .transform_values { |blocks| blocks.join.gsub(/^ {4}/, '') }
  end
  private_class_method :read
end
