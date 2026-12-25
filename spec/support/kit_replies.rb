# frozen_string_literal: true

require 'json'
require 'uri'
require_relative 'stub_server'

# Replies as the Permit API and a PDP give them, made from the operations in api-specs/ir.json. A
# reply has the keys in the path and the fields of the request, and else a value of the right kind.
# Each check is allowed, a list has one page, and a task is done.
module KitReplies
  KIT = JSON.parse(File.read(File.expand_path('../../api-specs/ir.json', __dir__)), max_nesting: 0)
  MODELS = KIT['models'].to_h { |model| [model['name'], model] }
  VALUES = {
    'any' => nil, 'date-time' => '2026-01-02T03:04:05Z', 'integer' => 1, 'uuid' => '1' * 32
  }.freeze
  # The question for the project and the environment of the API key.
  SCOPE = '/v2/api-key/scope'

  class << self
    # The status and the body for a request of a {StubServer}. `held` has more fields that the
    # server knows.
    def to(request, held = {})
      return [200, scope] if request.target == SCOPE

      path, query = request.target.split('?')
      operation, keys = find(request.http_method, path)
      return [501, "The spec kit has no #{request.http_method} #{path}."] unless operation

      given = { **held, **keys, **URI.decode_www_form(query.to_s).to_h }
      sent = request.body.empty? ? {} : JSON.parse(request.body)
      given.merge!(sent) if sent.is_a?(Hash)
      reply = operation['reply']
      # The highest status is that of a new object.
      [reply['statuses'].max, reply['type'] && body(reply, given, sent)]
    end

    def scope = { 'organization_id' => 'o', 'project_id' => 'p', 'environment_id' => 'e' }

    private

    # The operation, and the keys in the path. `/users/bulk` also fits `/users/{user_id}`, so the
    # path with the fewest keys counts.
    def find(http_method, path)
      rows = KIT['operations'].select { |row| row['http_method'] == http_method }
      found = rows.flat_map do |row|
        [row['path'], row['container_path']].compact.filter_map do |template|
          keys = keys(template, path)
          [row, keys] if keys
        end
      end
      found.min_by { |_, keys| keys.size }
    end

    # The keys in a path by the names of the fields that hold them: `{user_id}` is the `user` of a
    # role assignment, and the `key` of a user if it comes last.
    def keys(template, path)
      names = template.scan(/\{(\w+)\}/).flatten
      match = path.match(/\A#{template.gsub(/\{\w+\}/, '([^/]+)')}\z/) or return
      values = match.captures.map { |text| URI.decode_uri_component(text) }
      keys = names.map { |name| name.delete_suffix('_id') }.zip(values).to_h
      template.end_with?('}') ? { **keys, 'key' => values.last } : keys
    end

    def body(reply, given, sent)
      type = reply['type']
      return value(type, given, sent) unless type['kind'] == 'page'

      items = given.fetch('page', '1') == '1' ? [value(type['items'], given, sent)] : []
      return items unless reply['shapes'].include?('page')

      { 'data' => items, 'total_count' => items.size, 'page_count' => items.size }
    end

    # `given` is the value that the request has for it, if there is one.
    def value(type, given, sent, name = nil)
      case type['kind']
      when 'model' then model(type['name'], hash(given), sent)
      when 'map' then hash(given).transform_values { |item| value(type['values'], item, sent) }
      when 'list' then array(given).map { |item| value(type['items'], item, sent) }
      when 'enum' then given || enum(type['name'])
      when 'boolean' then given.to_s != 'false' # A filter comes as text.
      else plain(given) || VALUES.fetch(type['kind'], name)
      end
    end

    def enum(name) = name == 'TaskStatus' ? 'success' : MODELS[name]['values'].first
    def plain(given) = (given unless given.is_a?(Hash) || given.is_a?(Array))
    def hash(given) = given.is_a?(Hash) ? given : {}
    def array(given) = given.is_a?(Array) ? given : []

    def model(name, given, sent)
      MODELS[name]['fields'].each_with_object({}) do |field, model|
        key = field['name']
        # A list of checks gets one decision for each.
        found = given.fetch(key) { sent if field['type']['kind'] == 'list' && sent.is_a?(Array) }
        next unless field['required'] || field['secret'] || found

        model[key] = value(field['type'], found, sent, key)
      end
    end
  end
end

# Gives an example a server that stands in for the API and the PDP, and the environment variables of
# a process that uses it.
RSpec.shared_context 'with a server that answers everything' do
  include_context 'with stub servers'

  # More fields for the replies.
  let(:held) { {} }
  let(:server) do
    stub_server.tap { |server| server.always { |request| KitReplies.to(request, held) } }
  end
  let(:environment) do
    { 'PERMIT_API_KEY' => 'permit_key_of_a_spec', 'PERMIT_API_URL' => server.url,
      'PERMIT_PDP_URL' => server.url }
  end
end
