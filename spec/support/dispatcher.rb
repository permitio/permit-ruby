# frozen_string_literal: true

require 'json'
require 'time'

# Makes the calls of the shared cases, in the form of api-specs/conformance/README.md. It uses only
# public methods of the SDK, which has to be loaded already, and the standard library.
#
# It finds a method by its names in `ir.json`, and puts the arguments in place by the rules in
# docs/adding-operations.md. So a new operation needs no change here.
module Dispatcher
  # The SDK has no such option or call.
  class Unsupported < StandardError; end

  # Something has a name or a mark that the spec kit does not have.
  class WrongRequest < StandardError; end

  IR = JSON.parse(File.read(File.expand_path('../../api-specs/ir.json', __dir__))).freeze
  MODELS = IR['models'].to_h { |model| [model['name'], model] }.freeze
  OPERATIONS = IR['operations'].to_h { |row| [row.values_at('service', 'method').join('.'), row] }
                               .freeze

  # The methods without an operation of their own, in the form of an operation.
  HELPERS = {
    'permit.filterObjects' => {
      'service' => 'permit', 'method' => 'filterObjects', 'query' => [],
      'arguments' => [
        *OPERATIONS['permit.check']['arguments'].first(2),
        { 'name' => 'objects', 'in' => 'body', 'key' => 'objects', 'required' => true,
          'type' => { 'kind' => 'list', 'items' => { 'kind' => 'model', 'name' => 'Resource' } } },
        OPERATIONS['permit.check']['arguments'].last
      ]
    },
    'users.getAssignedRoles' => {
      'service' => 'users', 'method' => 'getAssignedRoles', 'query' => [],
      'arguments' => [{ 'name' => 'user', 'required' => true }, { 'name' => 'tenant' }].map do |row|
        { 'in' => 'query', 'key' => row['name'], 'type' => { 'kind' => 'string' }, **row }
      end,
      'paging' => { 'iterator' => { 'name' => 'getAssignedRoles' } }
    }
  }.freeze

  # Stands for a client whose services wait until the PDP has a change. The SDK gives that wait to a
  # service, and not to a client.
  Waiting = Data.define(:client, :seconds, :policy) do
    def close = client.close
  end

  class << self
    # Creates a client. `logger` takes the place of the one that writes to standard error.
    def open(options, logger: nil) = Permit::Client.new(**Options.read(options, logger))

    # Returns another view of a client: with another scope or time limit, or with a wait.
    def derive(client, change)
      raise WrongRequest, "a view has one change, and not #{change.size}" unless change.size == 1
      raise Unsupported, 'a service that waits has no other view' if client.is_a?(Waiting)

      name, value = change.first
      case name
      when 'scope' then client.with_scope(*Options.scope(value).values_at(:project, :environment))
      when 'timeout_ms' then client.with_timeout(value / 1000.0)
      when 'wait_for_sync' then waiting(client, Options.wait(value))
      else raise Unsupported, "the SDK has no view for #{name}"
      end
    end

    # Makes one call, and returns its result as JSON data. `watch` gets the call of the SDK alone,
    # and a function that writes the arguments once more.
    def dispatch(client, name, args, form: nil, watch: ->(call, _again = nil) { call.call })
      row = row(name)
      call = Arguments.new(row, args, form)
      target = service(client, row['service'])
      made = -> { read(call.pass(target, snake(row['method']))) }
      Results.of(watch.call(made, -> { call.again }))
    end

    # Returns the items of all pages, and reads a page when an item of it is needed.
    def iterate(client, name, args)
      row = row(name)
      iterator = row.dig('paging', 'iterator', 'name')
      raise Unsupported, "#{name} has no iterator" unless iterator

      Arguments.new(row, args, nil).pass(service(client, row['service']), snake(iterator))
               .lazy.map { |item| Results.of(item) }
    end

    # Describes an error. `stage` is `open`, `call`, or `closed` for a call on a closed client.
    def failure(error, stage) = Failures.of(error, stage)

    # What the SDK can do.
    def surface
      { 'operations' => OPERATIONS.keys, 'helpers' => HELPERS.keys, 'forms' => {},
        'options' => Options::ALL, 'capabilities' => %w[close iterate null] }
    end

    # The name of a service or a method in Ruby.
    def snake(name) = name.gsub(/(?<=[a-z0-9])(?=[A-Z])/, '_').downcase

    private

    def row(name)
      OPERATIONS[name] || HELPERS.fetch(name) { raise WrongRequest, "there is no method #{name}" }
    end

    def waiting(client, wait)
      Waiting.new(client: client, seconds: wait[:wait_for_sync], policy: wait[:sync_policy])
             .tap { |copy| service(copy, 'users') }
    end

    def service(client, name)
      unless client.is_a?(Waiting)
        return name == 'permit' ? client : client.public_send(snake(name))
      end

      service = service(client.client, name)
      raise Unsupported, "#{name} cannot wait" unless service.respond_to?(:wait_for_sync)

      service.wait_for_sync(client.seconds, policy: client.policy)
    end

    # A method that returns an iterator sends nothing until somebody reads it.
    def read(result) = result.is_a?(Permit::Pages) ? result.to_a : result
  end

  # The settings of a client.
  module Options
    SAME = %w[api_key api_url pdp_url facts_via_pdp default_tenant context ca_file].freeze
    SECONDS = { 'timeout_ms' => :timeout, 'api_timeout_ms' => :api_timeout,
                'pdp_timeout_ms' => :pdp_timeout }.freeze
    ALL = [*SAME, *SECONDS.keys, 'retry', 'scope', 'wait_for_sync', 'log'].freeze

    # Writes to standard error. The class Logger is a gem of its own in newer versions of Ruby.
    class Printer
      def debug? = true
      def debug(text) = Kernel.warn(text)
      def warn(text) = Kernel.warn(text)
    end

    module_function

    def read(options, logger)
      unknown = options.keys - ALL
      raise Unsupported, "the SDK has no option #{unknown.join(', ')}" if unknown.any?

      options.reduce({}) { |found, (name, value)| found.merge(setting(name, value, logger)) }
    end

    def setting(name, value, logger)
      case name
      when 'retry' then retries(value)
      when 'scope' then scope(value)
      when 'wait_for_sync' then wait(value)
      when 'log' then value ? { logger: logger || Printer.new } : {}
      when *SAME then { name.to_sym => Values.plain(value) }
      else { SECONDS.fetch(name) => value / 1000.0 }
      end
    end

    # `attempts` counts the first request too.
    def retries(value)
      return { max_retries: 0 } if value == false

      given = fields(value, %w[attempts backoff_ms])
      { max_retries: given.fetch('attempts') - 1, max_backoff: given.fetch('backoff_ms') / 1000.0 }
    end

    def scope(value) = fields(value, %w[project environment]).transform_keys(&:to_sym)

    def wait(value)
      given = fields(value, %w[ms policy])
      { wait_for_sync: given.fetch('ms') / 1000.0, sync_policy: given['policy'] }.compact
    end

    def fields(value, names)
      unknown = value.keys - names
      raise WrongRequest, "an option has no #{unknown.join(', ')}" if unknown.any?

      value
    end
  end

  # The arguments of one call, by position and by keyword.
  class Arguments
    # Several texts in a row are easy to mix up, so the SDK takes these by keyword.
    BY_NAME = {
      'accessRequests' => %w[config user tenant], 'elements.loginAs' => %w[user tenant],
      'permit.checkUrl' => %w[tenant]
    }.freeze
    # The one filter whose keyword is not its name in the request.
    RENAMED = { 'proj_id' => :project }.freeze
    # The one body that the SDK takes only as keywords, after the user.
    PERMISSIONS = 'UserPermissionsQuery'

    # Whether the SDK takes an argument by keyword.
    def self.keyword?(row, argument)
      return true if argument['in'] == 'header' || !argument['required']

      names = BY_NAME[row['service']] || BY_NAME["#{row['service']}.#{row['method']}"]
      (names || []).include?(argument['name'])
    end

    # `form` is nil, or `keywords` for a body whose fields are given as keywords.
    def initialize(row, args, form)
      raise Unsupported, "the SDK has no form #{form}" unless [nil, 'keywords'].include?(form)

      @row = row
      @args = args
      @form = form
      @left = copy(args)
      @given = []
      @named = {}
      row['arguments'].each { |argument| add(argument) }
      filters
      nothing_left
      @before = text
    end

    def pass(target, method)
      # The block gives each object itself, which is a resource already.
      block = :itself.to_proc if method == 'filter_objects'
      target.public_send(method, *@given, **@named, &block)
    end

    # The arguments after the call: the same if the SDK left the objects of the caller alone.
    def again = text == @before ? @args : { 'changed' => text }

    private

    def text = [@given, @named].inspect

    def add(argument)
      place = place(argument)
      return if !argument['required'] && !there?(place)

      value = Values.given(take(place), argument['type'])
      if fields?(argument, value)
        @given << value.delete(:user) if argument['type']['name'] == PERMISSIONS
        @named.merge!(value)
      elsif self.class.keyword?(@row, argument)
        @named[argument['name'].to_sym] = value
      else
        @given << value
      end
    end

    # Where a case has the argument. A point in a key leads into an object.
    def place(argument)
      argument['in'] == 'header' ? ['token'] : [argument['in'], *argument['key']&.split('.')]
    end

    # Whether the fields of the body are keywords.
    def fields?(argument, value)
      return false unless argument.values_at('in', 'key') == ['body', nil] && value.is_a?(Hash)

      @form == 'keywords' || argument['type']['name'] == PERMISSIONS
    end

    # A name that the method does not have is left, and then refused.
    def filters
      known = @row['query'].map { |param| param['name'] }
      @args.fetch('query', {}).each_key do |key|
        next unless there?(['query', key])

        if known.include?(key)
          @named[RENAMED.fetch(key, key.to_sym)] = Values.filter(key, take(['query', key]))
        elsif key.start_with?('attr_') && known.include?('attr_*')
          attributes = @named[:attributes] ||= {}
          attributes[key.delete_prefix('attr_')] = Values.plain(take(['query', key]))
        end
      end
    end

    def copy(json) = json.is_a?(Hash) ? json.transform_values { |item| copy(item) } : json

    def there?(place)
      *owners, name = place
      owner = owners.reduce(@left) { |json, key| json[key] if json.is_a?(Hash) }
      owner.is_a?(Hash) && owner.key?(name)
    end

    def take(place)
      raise WrongRequest, "there is no argument #{place.join('.')}" unless there?(place)

      *owners, name = place
      owners.reduce(@left) { |json, owner| json.fetch(owner) }.delete(name)
    end

    def nothing_left
      left = rest(@left)
      raise WrongRequest, "there are unknown arguments: #{JSON.generate(left)}" if left.any?
    end

    # What is left of an argument, without the objects whose fields were all taken.
    def rest(json)
      return json unless json.is_a?(Hash)

      json.transform_values { |item| rest(item) }.reject { |_, item| item == {} }
    end
  end

  # Turns the JSON of a case into what an application gives to the SDK.
  module Values
    FLOATS = { 'nan' => Float::NAN, 'inf' => Float::INFINITY, '-inf' => -Float::INFINITY }.freeze

    module_function

    # JSON data without its marks.
    def plain(json)
      return marked(*json.first) if mark?(json)

      case json
      when Array then json.map { |item| plain(item) }
      when Hash then json.transform_values { |item| plain(item) }
      else json
      end
    end

    def mark?(json) = json.is_a?(Hash) && json.size == 1 && json.first.first.start_with?('$')

    def marked(mark, content)
      case mark
      when '$int' then Integer(content, 10)
      when '$float' then FLOATS.fetch(content) { Float(content) }
      when '$bytes' then content.unpack1('m').force_encoding(Encoding::UTF_8)
      when '$data' then data(content)
      else raise WrongRequest, "there is no mark #{mark}"
      end
    end

    # An object whose own names can look like marks.
    def data(content)
      raise WrongRequest, 'the mark $data has no object' unless content.is_a?(Hash)

      content.transform_values { |item| plain(item) }
    end

    # The value of an argument or a field. A model is given as a Hash with the names of Ruby.
    def given(json, type)
      return plain(json) if mark?(json)

      case [type['kind'], json]
      in ['list', Array] then json.map { |item| given(item, type['items']) }
      in ['map', Hash] then json.transform_values { |item| given(item, type['values']) }
      in ['model', Hash] then model(json, type['name'])
      else plain(json)
      end
    end

    # The value of a filter. The cases write a time as a text.
    def filter(name, json)
      name.start_with?('timestamp_') && json.is_a?(String) ? Time.iso8601(json) : plain(json)
    end

    def model(json, name)
      fields = MODELS.fetch(name)['fields'].to_h { |field| [field['name'], field] }
      found = json.to_h do |key, value|
        field = fields.fetch(key) { raise WrongRequest, "#{name} has no field #{key}" }
        [ruby_name(field), given(value, field['type'])]
      end
      case name
      when 'AuthZenResource' then tenant(found)
      when 'AuthZenEvaluation' then action(found)
      when 'ProxyConfigCreate', 'ProxyConfigUpdate' then credential(found)
      else found
      end
    end

    # AuthZEN has no field for the tenant. The SDK has one.
    def tenant(fields)
      properties = fields[:properties]
      return fields unless properties.is_a?(Hash) && properties.key?('tenant')

      others = { properties: properties.except('tenant') }.reject { |_, left| left.empty? }
      { **fields.except(:properties), tenant: properties['tenant'], **others }
    end

    # The SDK takes the name of the action.
    def action(fields)
      (fields[:action] in { name: String => name, **nil }) ? { **fields, action: name } : fields
    end

    # The SDK has a type for the credential of a proxy config.
    def credential(fields)
      case fields[:secret]
      in Hash => headers then { **fields, secret: Permit::ProxyConfigSecret.headers(headers) }
      in String => text then { **fields, secret: login(text, fields[:auth_mechanism]) }
      else fields
      end
    end

    def login(text, mechanism)
      name, colon, password = text.partition(':')
      return Permit::ProxyConfigSecret.bearer(text) if mechanism != 'Basic' || colon.empty?

      Permit::ProxyConfigSecret.basic(name, password)
    end

    # Every Ruby object has a method `object_id`.
    def ruby_name(field)
      field['sdk_name'] == 'object_id' ? :object_uuid : field['sdk_name'].to_sym
    end
  end

  # Turns what the SDK returns into JSON data with the names of the API.
  module Results
    module_function

    def of(value)
      case value
      when nil, true, false, String, Integer, Float then value
      when Array then value.map { |item| of(item) }
      when Hash then data(value)
      when Time then value.getutc.iso8601(9)
      else object(value)
      end
    end

    # An object of the SDK.
    def object(value)
      case value
      when Permit::Model then record(value)
      when Permit::Page then fields(value, %i[items total_count page_count])
      when Permit::Scope then fields(value, %i[project environment])
      when Permit::UserSyncResult then fields(value, %i[user created])
      when Permit::Secret, Permit::ProxyConfigSecret then secret(value.reveal)
      else raise TypeError, "a result has a #{value.class}"
      end
    end

    def fields(value, names) = names.to_h { |name| [name.to_s, of(value.public_send(name))] }

    def secret(value) = value.is_a?(String) ? { '$secret_value' => value } : data(value)

    # An object with any names. One that looks like a mark is wrapped.
    def data(hash)
      found = hash.to_h { |name, item| [name.to_s, of(item)] }
      Values.mark?(found) ? { '$data' => found } : found
    end

    def record(model)
      MODELS.fetch(model.class.name.split('::').last)['fields'].to_h do |field|
        [field['name'], of(model.public_send(Values.ruby_name(field)))]
      end
    end
  end

  # Describes the errors of the SDK by their public classes, and never by their texts.
  module Failures
    # A class stands before the one that it is made from.
    KINDS = {
      Permit::UnauthorizedError => 'unauthorized', Permit::ForbiddenError => 'forbidden',
      Permit::NotFoundError => 'not_found', Permit::ConflictError => 'conflict',
      Permit::ValidationError => 'validation', Permit::RateLimitedError => 'rate_limited',
      Permit::ServerError => 'server', Permit::ApiError => 'api',
      Permit::TimeoutError => 'timeout', Permit::ConnectionError => 'connection',
      Permit::UnexpectedResponseError => 'unexpected_response'
    }.freeze
    READERS = { 'status' => :status, 'code' => :code, 'details' => :additional_info,
                'request_id' => :request_id, 'operation' => :operation }.freeze

    module_function

    def of(error, stage)
      parts = READERS.select { |_, reader| error.respond_to?(reader) }
                     .transform_values { |reader| Results.of(error.public_send(reader)) }
      { 'kind' => kind(error, stage), 'message' => error.message, 'native' => error.class.name,
        **parts.compact }
    end

    def kind(error, stage)
      case error
      when *KINDS.keys then KINDS.find { |type, _| error.is_a?(type) }.last
      when ArgumentError then stage == 'open' ? 'invalid_config' : 'invalid_argument'
      when Permit::StateError then stage == 'closed' ? 'closed' : 'invalid_argument'
      else 'other'
      end
    end
  end
end
