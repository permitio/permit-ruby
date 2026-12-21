# frozen_string_literal: true

module OpenapiClient
  # Validate the SSH shorthand and URL forms used for Git repositories.
  module RepositoryUrl
    module_function

    def valid?(url)
      return false unless repository_path?(url)

      prefix, separator, path = url.partition(':')
      return false if separator.empty?

      if path.start_with?('//')
        return false unless %w[git ssh https http].include?(prefix)

        prefix, _, path = path.delete_prefix('//').partition('/')
      end

      valid_authority?(prefix) && path.length > '.git'.length
    end

    def repository_path?(url)
      url.is_a?(String) && url.end_with?('.git') && !url.match?(/[[:space:][:cntrl:]]/)
    end

    def valid_authority?(authority)
      user, _, address = authority.rpartition('@')
      return false if user.include?('@') || authority.start_with?('@')

      host, separator, port = address.partition(':')
      host.match?(/\A[\w.-]+\z/) && (separator.empty? || port.match?(/\A\d+\z/))
    end
  end
end
