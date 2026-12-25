# frozen_string_literal: true

require 'prism'
require_relative 'dispatcher'

# MIGRATION.md as data: each change with its code and its tables.
module MigrationGuide
  ROOT = File.expand_path('../..', __dir__)
  FILE = 'MIGRATION.md'
  TEXT = File.read(File.join(ROOT, FILE))
  SKILL = '.agents/skills/permit-ruby-migrate/SKILL.md'

  # Applications name these IDs in their tickets and reports, so an ID never changes. Ruby does not
  # report the first ones.
  SILENT = (1..17).map { |number| format('RUBY-1-%02d', number) }.freeze
  IDS = (SILENT + (20..27).map { |number| "RUBY-1-#{number}" }).freeze

  HEADING = /^\#{2,3} (.+)$/
  ID = /\A(RUBY-1-\d\d) · /
  FENCE = /^(?:([^\n]+):\n\n)?```(\w+)\n(.*?)^```$/m

  # A block of code with the word above it. `line` is where the code starts in the file.
  Block = Data.define(:label, :language, :code, :line)

  # The text under a heading, up to the next one. `line` is the one after the heading.
  Section = Data.define(:title, :text, :line) do
    # The ID of a change, or nil.
    def id = title[ID, 1]

    def blocks
      text.to_enum(:scan, FENCE).map do
        match = Regexp.last_match
        Block.new(label: match[1], language: match[2], code: match[3],
                  line: line + text[0...match.begin(3)].count("\n"))
      end
    end

    # The text without the code and the tables.
    def prose = text.gsub(FENCE, '').gsub(/^\|.*$/, '')

    # The rows of each table. A row is a Hash from the head of a column to a cell.
    def tables
      text.gsub(FENCE, '').scan(/(?:^\|.*\n)+/).map do |table|
        heads, _, *rows = table.lines.map { |row| row.split('|')[1..-2].map(&:strip) }
        rows.map { |cells| heads.zip(cells).to_h }
      end
    end
  end

  class << self
    # The parts of a page of Markdown.
    def sections(text = TEXT)
      starts = text.to_enum(:scan, HEADING).map { Regexp.last_match }
      ends = starts.drop(1).map { |match| match.begin(0) } << text.size
      starts.zip(ends).map do |match, last|
        Section.new(title: match[1], text: text[match.end(0)...last],
                    line: text[0...match.end(0)].count("\n") + 1)
      end
    end

    # The changes.
    def entries = sections.select(&:id)

    def entry(id) = entries.find { |entry| entry.id == id }

    # The names that a link to a heading can have, as GitHub makes them.
    def anchors(text = TEXT)
      sections(text).map do |section|
        section.title.downcase.gsub(/[^a-z0-9 _-]/, '').tr(' ', '-')
      end
    end

    # What the links lead to.
    def links = TEXT.scan(/\]\(([^)\s]+)\)|^\[[^\]]+\]: (\S+)/).flatten.compact

    # What a text has as code.
    def code(text) = text.scan(/`([^`]+)`/).flatten
  end

  # Finds the names in a piece of new code that the SDK does not have.
  class Names < Prism::Visitor
    SERVICES = Permit::Services.constants.to_h do |name|
      [Dispatcher.snake(name.name).to_sym, Permit::Services.const_get(name)]
    end
    CLASSES = [Permit, Permit::Models].flat_map do |type|
      type.constants.map { |name| type.const_get(name) }.grep(Class)
    end
    CREATE = Permit::Client.instance_method(:initialize)
    ARGUMENTS = SERVICES.values.flat_map do |type|
      type.public_instance_methods(false).flat_map { |name| type.instance_method(name).parameters }
    end
    # The methods, and the names of their arguments.
    KNOWN = [*SERVICES.values, *CLASSES].flat_map(&:public_instance_methods).to_set +
            [*ARGUMENTS, *CREATE.parameters].map(&:last)
    CORE = [Array, Hash, Integer, String, Time].flat_map(&:public_instance_methods).to_set
    # A name alone, or as a keyword: `extended_roles`, `api_key:` or `max_retries: 0`.
    ALONE = /\A([a-z]\w*\??)(?:: ?\w*)?\z/

    attr_reader :unknown

    # The unknown names in `extended_roles`, `Permit::Page` or `permit.users.get(key)`.
    def self.unknown_in(code)
      name = code[ALONE, 1]
      return (KNOWN + %i[nil true false]).include?(name.to_sym) ? [] : [code] if name

      result = Prism.parse(code)
      return [code] unless result.success?

      new.tap { |names| result.value.accept(names) }.unknown
    end

    def initialize
      super
      @unknown = []
    end

    def visit_constant_path_node(node)
      Object.const_get(node.slice) if node.slice.start_with?('Permit')
    rescue NameError
      unknown << node.slice
    end

    def visit_call_node(node)
      unknown << node.slice unless known?(node)
      super
    end

    private

    # Whether the SDK has the method with these keywords. For a call on a value, such as
    # `user.email`, whether anything in the SDK has a method of this name.
    def known?(node)
      type = type_of(node.receiver)
      if type
        type.public_method_defined?(node.name) &&
          takes?(type.instance_method(node.name), node, fields(type, node.name))
      elsif node.slice.start_with?('Permit::Client.new')
        takes?(CREATE, node)
      else
        !on_value?(node) || KNOWN.include?(node.name) || CORE.include?(node.name)
      end
    end

    # Whether it is a call on a value, and not `JSON.generate` or `user`.
    def on_value?(node) = node.receiver && !node.receiver.is_a?(Prism::ConstantReadNode)

    # The class of `permit`, of `permit.users` and of `users`, or nil.
    def type_of(node)
      return unless node.is_a?(Prism::CallNode)
      return Permit::Client if node.name == :permit
      return if node.receiver && type_of(node.receiver) != Permit::Client

      SERVICES[node.name]
    end

    def takes?(method, node, fields = [])
      last = node.arguments&.arguments&.last
      return true unless last.is_a?(Prism::KeywordHashNode)

      names = last.elements.grep(Prism::AssocNode).map { |pair| pair.key.unescaped.to_sym }
      (names - method.parameters.map(&:last) - fields).empty?
    end

    # The fields of the model that a method also takes as keywords.
    def fields(type, method)
      body = operation(type, method)&.fetch('arguments')&.find do |argument|
        argument['in'] == 'body' && !argument['key'] && argument['type']['kind'] == 'model'
      end
      return [] unless body

      Dispatcher::MODELS.fetch(body['type']['name'])['fields']
                        .map { |field| Dispatcher::Values.ruby_name(field) }
    end

    # The row of the kit for a method.
    def operation(type, method)
      Dispatcher::OPERATIONS.values.find do |row|
        SERVICES[Dispatcher.snake(row['service']).to_sym] == type &&
          Dispatcher.snake(row['method']) == method.name
      end
    end
  end
end
