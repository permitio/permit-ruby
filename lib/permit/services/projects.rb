# frozen_string_literal: true

require_relative '../internal/service'

module Permit
  module Services
    # The projects of the organization that the API key belongs to. The scope of the client does not
    # matter here: a method that acts on one project takes its key or its ID.
    #
    # An API key of the organization works for every project. The key of a project or an environment
    # reads only its own project, and cannot create one. A change needs a key with write or admin
    # access to the project.
    class Projects < Internal::Service
      # Creates a project. This needs an API key of the organization.
      #
      #     permit.projects.create(key: 'shop', name: 'Shop')
      #
      # @param project [Models::ProjectCreate, Hash] the project to create
      # @param fields the same as keywords, in place of `project`
      # @return [Models::ProjectRead] the new project
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ConflictError] if there is already a project with this key
      # @raise [ForbiddenError] if the API key may not create projects
      # @raise [Error] if the call fails
      def create(project = UNSET, **fields)
        one(Routes::PROJECTS_CREATE, Models::ProjectRead,
            body: body(Models::ProjectCreate, project, fields, 'project'))
      end

      # Deletes a project with its environments and all their data.
      #
      # @param project [String] the key or ID of the project
      # @return [nil]
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [ForbiddenError] if the API key may not delete the project, or a policy guard
      #   protects one of its environments
      # @raise [NotFoundError] if there is no such project, unless an earlier attempt of this call
      #   may have deleted it
      # @raise [Error] if the call fails
      def delete(project) = none(Routes::PROJECTS_DELETE, keys: { proj_id: project })

      # Reads a project.
      #
      # @param project [String] the key or ID of the project
      # @return [Models::ProjectRead] the project
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such project
      # @raise [Error] if the call fails
      def get(project) = one(Routes::PROJECTS_GET, Models::ProjectRead, keys: { proj_id: project })

      # Reads one page of the projects that the API key may read.
      #
      # @param page [Integer] the number of the page, from 1
      # @param per_page [Integer, nil] how many items a page has, at most 100. The API gives 30 by
      #   default.
      # @return [Page<Models::ProjectRead>] the page, without a total count
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def list(page: 1, per_page: nil)
        page(Routes::PROJECTS_LIST, Models::ProjectRead, page, per_page)
      end

      # Reads all pages of {#list}, each one when a loop gets there.
      #
      #     permit.projects.all.each { |project| puts project.key }
      #
      # @param page [Integer] the number of the first page to read
      # @param per_page [Integer, nil] how many items one request asks for. The default is the most,
      #   100.
      # @return [Pages<Models::ProjectRead>] the items of all pages
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [Error] if the call fails
      def all(page: 1, per_page: nil)
        pages(Routes::PROJECTS_LIST, Models::ProjectRead, page, per_page)
      end

      # Changes a project. Fields that the changes leave out stay as they are.
      #
      # @param project [String] the key or ID of the project
      # @param changes [Models::ProjectUpdate, Hash] the fields to change, with their new values
      # @param fields the same as keywords, in place of `changes`
      # @return [Models::ProjectRead] the project after the changes
      # @raise [ArgumentError] if an argument is not valid. Nothing is sent then.
      # @raise [NotFoundError] if there is no such project
      # @raise [Error] if the call fails
      def update(project, changes = UNSET, **fields)
        one(Routes::PROJECTS_UPDATE, Models::ProjectRead,
            keys: { proj_id: project },
            body: body(Models::ProjectUpdate, changes, fields, 'changes'))
      end
    end
  end
end
