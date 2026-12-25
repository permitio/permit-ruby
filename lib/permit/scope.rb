# frozen_string_literal: true

module Permit
  # The project and the environment that the calls of a client act on.
  #
  # @!attribute [r] project
  #   @return [String, nil] the key or the ID of the project. It is nil if the API key belongs to an
  #     organization.
  # @!attribute [r] environment
  #   @return [String, nil] the key or the ID of the environment. It is nil if the API key belongs
  #     to an organization or a project.
  Scope = Data.define(:project, :environment) do
    # Reads what the API says about an API key.
    #
    # @api private
    def self.load(json, at)
      object = Internal::Types.expect(json, Hash, at)
      Internal::Types::TEXT.load(object['organization_id'], "#{at}.organization_id")
      project, environment = %w[project_id environment_id].map do |name|
        value = object[name]
        value.nil? ? nil : Internal::Types::FILLED.load(value, "#{at}.#{name}")
      end
      new(project: project, environment: environment)
    end
  end
end
