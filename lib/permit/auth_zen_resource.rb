# frozen_string_literal: true

require_relative 'model'

module Permit
  # A resource, in the words of AuthZEN: one object, or a whole type. The methods of
  # {Services::AuthZen} also take a Hash with these fields.
  #
  # Name the tenant with `tenant:`. The client does not add its default tenant here. For an
  # evaluation without a tenant, the PDP container ignores the roles that the subject has in a
  # tenant, and can ignore those on the object too. The cloud PDP decides in the tenant `default`.
  #
  # A resource that {Services::AuthZen#search_resources} finds has no tenant. Name it before an
  # evaluation:
  #
  #     found.first.with(tenant: 'acme')
  class AuthZenResource < Model
    # @api private
    FIELDS = {
      type: Internal::Field.of(
        'type',
        Internal::Types::FILLED,
        required: true,
        refuses: %i[blank colon]
      ),
      id: Internal::Field.of('id', Internal::Types::FILLED, refuses: %i[blank]),
      tenant: Internal::Field.of('tenant', Internal::Types::TEXT, refuses: %i[blank]),
      properties: Internal::Field.of(
        'properties',
        Internal::Types.map(Internal::Types::ANY),
        default: {},
        redacted: true
      )
    }.freeze

    # Reads a result of a search, which is always one object. A stored attribute called `tenant` is
    # left out, because an evaluation would take it for the tenant to decide in.
    #
    # @api private
    def self.load(json, at)
      object = Internal::Types.expect(json, Hash, at).except('tenant')
      type = Internal::Types.nested('type', Internal::Types::TEXT).load(object, at)
      raise Internal::Malformed, "#{at}.type holds a colon" if type.include?(':')

      Internal::Types.nested('id', Internal::Types::TEXT).load(object, at)
      properties = object['properties']
      object['properties'] = properties.except('tenant') if properties.is_a?(Hash)
      super(object, at)
    end

    # The methods of the same names describe the parameters.
    #
    # @raise [ArgumentError] if a value cannot be sent
    def initialize(type:, id: UNSET, tenant: UNSET, properties: UNSET)
      super
      return unless self.properties.key?('tenant')

      raise ArgumentError, 'AuthZenResource.properties has the name tenant, which the PDP takes ' \
                           'for the tenant. Leave it out, and give the tenant as tenant.'
    end

    # The key of the type, such as `document`. It cannot have a colon.
    # @return [String]
    def type = read(:type)

    # The key of the object. Leave it out to ask about the whole type. A result of a search always
    # has it.
    # `nil` is refused, because it would turn a question about an object into one about its type.
    # @return [String, nil]
    def id = read(:id)

    # The key of the tenant, which is sent as the property `tenant`.
    #
    # The PDP counts the roles that the subject has in this tenant, and does not compare it with the
    # tenant of the stored object. Take the key from your own data, not from the request.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [String, nil]
    def tenant = read(:tenant)

    # The PDP reads them as the attributes of the object. In the PDP container, they win over the
    # stored attributes of the same name, and two Hashes under one name are merged. Those of a found
    # resource are the stored attributes of the object.
    #
    # The name `tenant` is refused here, because the PDP would take it for the tenant.
    # `nil` is refused, so leave the field out if there is no value.
    # @return [Hash{String => Object}] an empty Hash if there are none
    def properties = read(:properties)

    # AuthZEN has no field for the tenant, so the PDP reads it from the properties.
    #
    # @api private
    def dump
      json = super
      return json unless tenant

      json.except('tenant').merge('properties' => { 'tenant' => tenant, **properties })
    end
  end
end
