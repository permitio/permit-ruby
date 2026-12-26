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
        value.nil? ? nil : key(value, "#{at}.#{name}")
      end
      if project.nil? && environment
        raise Internal::Malformed, "#{at}.project_id is missing, but environment_id is there"
      end

      new(project: project, environment: environment)
    end

    # A key that cannot be a part of a URL is a mistake of the reply, and not of the caller.
    def self.key(value, at)
      Internal::Url.key(Internal::Types::FILLED.load(value, at), at)
    rescue ArgumentError => e
      raise Internal::Malformed, e.message.chomp('.'), cause: nil
    end
    private_class_method :key
  end
end
