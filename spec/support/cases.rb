# frozen_string_literal: true

require 'json'
require 'net/http'
require 'open3'
require 'pp'
require_relative 'dispatcher'
require_relative 'test_logger'

# Plays the shared cases of api-specs/conformance. The server of the spec kit gives the replies, and
# compares the requests and the result with the case.
module Cases
  KIT = File.expand_path('../../api-specs', __dir__)
  FORMAT = 1
  # Every key that a case can have. A new one can change its meaning, so it is refused.
  KEYS = %w[about args client derive do fail hides id may_skip ok operation repeat reply request
            take].freeze

  # The cases that expect an error for a null which this SDK leaves out, as the API does. Here they
  # prove that the request has everything but this null. The table of these fields is LEFT_OUT in
  # api-specs/emitter.py.
  NULL_LEFT_OUT = %w[
    conditionSets.create/refuses-null-ConditionSetCreate.description
    environments.copy/refuses-null-EnvironmentCreate.description
    projects.create/refuses-null-ProjectCreate.description
    resourceActionGroups.create/refuses-null-ResourceActionGroupCreate.description
    resourceActions.create/refuses-null-ResourceActionCreate.description
    resourceAttributes.create/refuses-null-ResourceAttributeCreate.description
    resourceRelations.create/refuses-null-RelationCreate.description
    resourceRoles.create/refuses-null-ResourceRoleCreate.description
    resources.create/refuses-null-ResourceCreate.description
    roles.create/refuses-null-RoleCreate.description
    tenants.addUser/refuses-null-UserCreate.email
    tenants.addUser/refuses-null-UserCreate.first_name
    tenants.addUser/refuses-null-UserCreate.last_name
    tenants.bulkCreate/refuses-null-TenantCreate.description
  ].freeze

  # A case, with the texts that its mark `$secret` names.
  Case = Data.define(:row, :secrets) do
    def id = row['id']

    def null_left_out? = NULL_LEFT_OUT.include?(id)

    # The ways to give the arguments. Fields of a body can also be keywords.
    def forms
      operation = Dispatcher::OPERATIONS[row['do']]
      body = operation && operation['arguments'].find { |argument| argument['in'] == 'body' }
      one = body && body['key'].nil? && body['type']['kind'] == 'model'
      one && !row.key?('take') ? [nil, 'keywords'] : [nil]
    end
  end

  class << self
    def all = Dir["#{KIT}/conformance/*.json"].flat_map { |path| read(path) }

    # The cases that the variable CASES picks by the beginnings of their `do`, such as
    # `CASES=roles.,resourceRoles.`, or all.
    def picked(beginnings = ENV.fetch('CASES', '').split(','))
      return all if beginnings.empty?

      found = all.select { |one| one.row['do'].start_with?(*beginnings) }
      raise "CASES=#{beginnings.join(',')} picks no case" if found.empty?

      found
    end

    # Returns every difference between a case and what the SDK does, in all its forms.
    def problems(test)
      test.forms.flat_map do |form|
        server.problems(test, form).map { |text| form ? "With #{form}: #{text}" : text }
      end
    end

    # Returns what is wrong with the requests of a call whose body had a null that is left out.
    def problems_without_null(given, requests)
      return ["#{requests.size} requests and not one"] unless requests.one?

      sent = JSON.parse(requests.first.fetch('body') || 'null', max_nesting: 0)
      items = without_null(given)
      wanted = items.is_a?(Array) ? { 'operations' => items } : items
      sent == wanted ? [] : ["The body is #{sent}, and not #{wanted}"]
    end

    private

    def without_null(json)
      case json
      when Array then json.map { |item| without_null(item) }
      when Hash then json.compact.transform_values { |item| without_null(item) }
      else json
      end
    end

    def read(path)
      file = JSON.parse(File.read(path), max_nesting: 0)
      raise "#{path} has the format #{file['format']}" unless file['format'] == FORMAT

      file['cases'].map { |row| Case.new(row: row, secrets: file['secrets']) }
    end

    # It ends with this process, because its standard input ends then.
    def server = @server ||= Server.new
  end

  # The server of the kit, in a process of its own.
  class Server
    def initialize
      @input, output = Open3.popen2('python3', '-B', "#{KIT}/kit.py", 'stub', '--until-eof')
      ready = JSON.parse(output.gets || raise('The spec kit did not start. It needs Python 3.11.'))
      @urls = { 'api_url' => ready['api'], 'pdp_url' => ready['pdp'] }
      control = URI(ready['control'])
      @control = Net::HTTP.start(control.host, control.port, nil)
    end

    def problems(test, form)
      command('/case', { id: test.id })
      result = Play.new(test, @urls, form).result
      return verdict(result) unless test.null_left_out?

      requests = read(@control.get('/requests')).fetch('requests')
      Cases.problems_without_null(test.row.dig('args', 'body'), requests) +
        verdict('unsupported' => 'null_left_out')
    end

    private

    def verdict(result) = command('/verdict', result).fetch('problems')

    # Net::HTTP of Ruby 3.3 and 3.4 warns about a body without a Content-Type.
    def command(path, json)
      read(@control.post(path, JSON.generate(json, max_nesting: 0),
                         'Content-Type' => 'application/json'))
    end

    def read(reply)
      raise "The spec kit says: #{reply.body}" unless reply.code == '200'

      JSON.parse(reply.body, max_nesting: 0)
    end
  end

  # Makes the calls of one case.
  class Play
    def initialize(test, urls, form)
      unknown = test.row.keys - KEYS
      raise "#{test.id} has the unknown keys #{unknown.join(', ')}" if unknown.any?

      @row = test.row
      @secrets = test.secrets
      @urls = urls
      @form = form
      @logger = TestLogger.new
      @shown = []
    end

    # The result in the form that the server takes. If the case hides something, it has all texts
    # that the SDK showed.
    def result
      client = nil
      found = attempt('open') { client = open }
      found = attempt('call') { view(client) } if client
      found = calls(found['ok']) if client && found.key?('ok')
      return found unless @row['hides']

      { **found, 'texts' => [*@shown, *prints(client), *prints(*models), *@logger.lines] }
    ensure
      client&.close
    end

    private

    def attempt(stage)
      { 'ok' => yield }
    rescue Dispatcher::Unsupported, Dispatcher::WrongRequest
      raise
    rescue StandardError, NotImplementedError => e
      @shown.concat(traces(e))
      { 'fail' => Dispatcher.failure(e, stage) }
    end

    def open
      options = { 'api_key' => @secrets.fetch('api_key'), **@urls, **@row.fetch('client', {}) }
      Dispatcher.open(reveal(options), logger: @logger)
    end

    def view(client)
      @row['derive'] ? Dispatcher.derive(client, reveal(@row['derive'])) : client
    end

    # The result of the last call.
    def calls(client)
      Array.new(@row.fetch('repeat', 1)) { attempt('call') { call(client) } }.last
    end

    def call(client)
      args = reveal(@row['args'])
      if @row.key?('take')
        items = Dispatcher.iterate(client, @row['do'], args)
        return @row['take'] ? items.first(@row['take']) : items.to_a
      end

      watch = ->(made, _again) { made.call.tap { |value| @shown.concat(prints(value)) } }
      Dispatcher.dispatch(client, @row['do'], args, form: @form, watch: watch)
    end

    def reveal(json)
      case json
      when Array then json.map { |item| reveal(item) }
      when Hash
        return @secrets.fetch(json['$secret']) if json.keys == ['$secret']

        json.transform_values { |item| reveal(item) }
      else json
      end
    end

    # The body as a model, which an application can print too.
    def models
      types = Dispatcher::OPERATIONS[@row['do']]['arguments'].filter_map do |argument|
        argument['type'] if argument['in'] == 'body' && argument['type']['kind'] == 'model'
      end
      types.map do |type|
        fields = Dispatcher::Values.given(reveal(@row['args']['body']), type)
        Permit::Models.const_get(type['name']).new(**fields)
      end
    end

    # The error and those that caused it, as Ruby prints them.
    def traces(error)
      return [] unless error

      [error.message, error.detailed_message, error.full_message(highlight: false),
       *prints(error), *traces(error.cause)]
    end

    def prints(*things)
      things.flat_map do |thing|
        [thing.inspect, thing.to_s, thing.pretty_inspect].map do |text|
          text.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
        end
      end
    end
  end
end
