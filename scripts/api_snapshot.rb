# frozen_string_literal: true

# Prints the public API of the SDK: each class with its superclass, each method with its parameters
# and their defaults, and the value of each constant. What is marked `@api private` is not in it.
# spec/api_snapshot_spec.rb compares it with api.txt, so a change of the API shows in a review.
#
#     bundle exec ruby scripts/api_snapshot.rb > api.txt

require 'pp'
require 'yard'
require_relative '../lib/permit'

# YARD loads a file of irb for its parser of Ruby 1.8, and Ruby 4.0 warns about that.
verbose = $VERBOSE
$VERBOSE = nil
require 'yard/parser/ruby/legacy/ruby_lex'
$VERBOSE = verbose

# Ruby knows which methods there are, and YARD knows the source of a default and the tags.
class ApiSnapshot
  LIBRARY = File.expand_path('../lib/**/*.rb', __dir__)
  # The version changes with each release, and the API does not.
  WITHOUT_VALUE = %w[Permit::VERSION].freeze
  # What Ruby gives to each class of `Data.define`.
  OF_DATA = %i[[] inspect members new].freeze

  # Reading the library takes a second, so it is done once.
  def self.text = @text ||= new.text

  def initialize
    YARD::Registry.clear
    YARD.parse(LIBRARY)
  end

  def text = "#{lines(Permit).join("\n")}\n"

  private

  # A module with its methods, and then everything in it.
  def lines(owner)
    names = owner.constants(false).sort.reject { |name| hidden?("#{owner}::#{name}") }
    inner, values = names.partition { |name| type?(owner.const_get(name), "#{owner}::#{name}") }
    [title(owner), *values.map { |name| "  #{constant(owner, name)}" }, *class_methods(owner),
     *instance_methods(owner), *inner.flat_map { |name| ['', *lines(owner.const_get(name))] }]
  end

  # Whether a constant is the place where a class or a module has its name from.
  def type?(value, path) = value.is_a?(Module) && value.name == path

  def constant(owner, name)
    return name.to_s if WITHOUT_VALUE.include?("#{owner}::#{name}")

    "#{name} = #{owner.const_get(name).inspect}"
  end

  def title(owner)
    return "module #{owner}" unless owner.is_a?(Class)

    parent = owner.superclass
    parent = parent.superclass while internal?(parent)
    mixins = owner.ancestors - parent.ancestors - [owner]
    ["class #{owner}#{" < #{parent}" unless parent == Object}",
     *mixins.reject { |mixin| internal?(mixin) }.map { |mixin| "  include #{mixin}" }]
  end

  def class_methods(owner)
    names = owner.singleton_methods(false).sort - (data?(owner) ? OF_DATA : [])
    found = names.reject { |name| hidden?("#{owner}.#{name}") }
                 .map { |name| "  def self.#{name}#{parameters(owner.method(name), '.')}" }
    [*maker(owner), *found]
  end

  # How to make an object of a class, if the class says it.
  def maker(owner)
    return unless owner.is_a?(Class) && owner.respond_to?(:new) && !hidden?("#{owner}#initialize")
    return "  def self.new(#{owner.members.map { |name| "#{name}:" }.join(', ')})" if data?(owner)

    make = owner.instance_method(:initialize)
    "  def self.new#{parameters(make, '#')}" if make.owner == owner
  end

  # The methods of the class, and those that it has from an internal module.
  def instance_methods(owner)
    methods = owner.public_instance_methods.map { |name| owner.instance_method(name) }
    methods = methods.select { |method| shown?(method, owner) }
    methods.sort_by(&:name).map { |method| "  def #{method.name}#{parameters(method, '#')}" }
  end

  def shown?(method, owner)
    return false if hidden?("#{owner}##{method.name}")
    return true if method.owner == owner

    internal?(method.owner) && !Object.method_defined?(method.name)
  end

  def parameters(method, separator)
    path = "#{method.owner}#{separator}#{method.original_name}"
    defaults = YARD::Registry.at(path)&.parameters.to_h
    texts = method.parameters.map { |kind, name| parameter(kind, name, defaults) }
    texts.empty? ? '' : "(#{texts.join(', ')})"
  end

  def parameter(kind, name, defaults)
    # Ruby gives a parameter without a name its sign as the name.
    return name.to_s if %i[* ** &].include?(name)

    case kind
    when :opt then "#{name} = #{source(defaults, name)}"
    when :key then "#{name}: #{source(defaults, "#{name}:")}"
    when :keyreq then "#{name}:"
    when :rest then "*#{name}"
    when :keyrest then "**#{name}"
    when :block then "&#{name}"
    else name.to_s
    end
  end

  def source(defaults, name) = defaults.fetch(name.to_s).gsub(/\s+/, ' ')

  def hidden?(path) = YARD::Registry.at(path)&.tag(:api)&.text == 'private'

  def internal?(owner) = owner.name.to_s.start_with?('Permit::Internal::')

  def data?(owner) = owner.is_a?(Class) && owner.superclass == Data
end

puts ApiSnapshot.text if $PROGRAM_NAME == __FILE__
