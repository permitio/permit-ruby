# frozen_string_literal: true

require 'json'
require 'permit/generated/models'
require 'support/subprocess'

RSpec.describe 'Permit::Models' do
  include Subprocess

  # The models of the kit that are generated, by their names.
  def self.models
    @models ||= begin
      by_hand = %w[AuthZenDecision AuthZenEvaluation AuthZenResource AuthZenSubject CheckRequest
                   Resource User UserPermissionsQuery]
      ir = File.read(File.expand_path('../../api-specs/ir.json', __dir__))
      JSON.parse(ir, symbolize_names: true)[:models]
          .reject { |model| model[:internal] || by_hand.include?(model[:name]) }
          .to_h { |model| [model[:name], model] }
    end
  end

  def self.objects(except: nil)
    models.values.select { |model| model[:kind] == 'object' && model[:direction] != except }
  end

  let(:models) { self.class.models }
  # What a request has without a word of the caller, by model.
  let(:always_sent) { { 'RoleDerivationSettings' => { 'no_direct_roles_on_object' => false } } }

  # An object of JSON with every field of a model. The texts of a field that does not show are
  # 'hidden'.
  def json_of(name, text = 'open')
    models.fetch(name)[:fields].to_h do |field|
      [field[:name], value_of(field[:type], field[:secret] || field[:redacted] ? 'hidden' : text)]
    end
  end

  def value_of(type, text)
    case type
    in { kind: 'string' | 'uuid' | 'enum' } | { name: 'ProxyConfigSecret' } then text
    in { kind: 'integer' } then 7
    in { kind: 'boolean' } then true
    in { kind: 'date-time' } then '2026-01-02T03:04:05.000000Z'
    in { kind: 'any' } then { 'a name' => [text, 1.5, nil] }
    in { kind: 'list', items: } then [value_of(items, text)]
    in { kind: 'map', values: } then { 'a name' => value_of(values, text) }
    in { kind: 'model', name: } then json_of(name, text)
    in { kind: 'union' } then [text]
    end
  end

  def model(name) = Permit::Models.const_get(name)

  it 'has a class or a module for each model of the kit that a caller sees' do
    expect(Permit::Models.constants.map(&:to_s)).to match_array(models.keys)
  end

  it 'loads without a warning' do
    expect(run_ruby("require 'permit-sdk'; require 'permit/generated/models'")).to eq('')
  end

  it 'has no field with the name of a method that every model has' do
    taken = Permit::Model.instance_methods + Permit::Model.private_instance_methods
    names = self.class.objects.map { |object| object[:name] }
    clashes = names.to_h { |name| [name, model(name).fields.keys & taken] }

    expect(clashes.reject { |_, fields| fields.empty? }).to eq({})
  end

  objects.each do |object|
    describe object[:name] do
      let(:json) { json_of(object[:name]) }
      let(:read) { model(object[:name]).load(json, 'reply') }

      it 'reads every field, takes the same from a caller, and sends it' do
        values = read.class.fields.keys.map { |name| read.public_send(name) }

        expect(values).to all(satisfy { |value| !value.nil? })
        expect(read.class.from(read.to_h, 'body')).to eq(read)
        expect(read.dump).to eq(json)
      end

      it 'shows no credential and no personal data' do
        expect(read.inspect).not_to include('hidden')
      end
    end
  end

  objects(except: 'request').each do |object|
    it "refuses a #{object[:name]} only without a field that a reply always has" do
      always, others = object[:fields].partition { |field| field[:required] }
      json = json_of(object[:name]).except(*others.map { |field| field[:name] })

      expect(model(object[:name]).load(json, 'reply').dump)
        .to eq({ **always_sent.fetch(object[:name], {}), **json })
      always.each do |field|
        expect { model(object[:name]).load(json.except(field[:name]), 'reply') }
          .to raise_error(internal('Malformed'), "reply.#{field[:name]} is missing")
      end
    end
  end

  objects(except: 'reply').each do |object|
    it "names in #{object[:name]} what a caller has to give", :unhooked do
      fields = model(object[:name]).fields
      cleared = object[:fields].select { |field| field[:required] && field[:clears] }
      keywords = model(object[:name]).instance_method(:initialize).parameters
      required = keywords.filter_map { |kind, name| name if kind == :keyreq }

      expect(required.map { |name| fields.fetch(name).wire })
        .to eq(object[:required_arguments] + cleared.map { |field| field[:name] })
      expect(fields.select { |_, field| field.required }.keys).to match_array(required)
      expect(fields.keys).to match_array(keywords.map(&:last))
    end
  end

  describe 'nil' do
    let(:invite) { { email: 'jane@example.com', role_id: 'r', tenant_id: 't', status: 'pending' } }
    let(:nothing) { { first_name: nil, key: nil, last_name: nil, resource_instance_id: nil } }
    let(:nulls) { nothing.transform_keys(&:to_s) }

    it 'removes a stored value' do
      expect(model('UserUpdate').new(email: nil).dump).to eq('email' => nil)
      expect(model('UserInviteUpdate').new(**invite, **nothing).dump).to include(nulls)
    end

    it 'has to be named where it would remove a value that the caller forgot' do
      expect { model('UserInviteUpdate').new(**invite) }.to raise_error(
        ArgumentError, 'missing keywords: :first_name, :key, :last_name, :resource_instance_id'
      )
      expect { model('ProxyConfigCreate').new(key: 'a', name: 'b') }
        .to raise_error(ArgumentError, 'missing keyword: :secret')
    end

    it 'is sent where the API wants the name of the field' do
      expect(model('UserInviteCreate').new(**invite).dump).to include(nulls)
      expect(model('UserInviteApprove').new(email: 'a', key: 'b').dump)
        .to eq('attributes' => nil, 'email' => 'a', 'key' => 'b')
    end

    it 'is left out of a new user' do
      user = model('UserCreate').new(key: 'jane', email: nil, first_name: nil, last_name: nil)

      expect(user.dump).to eq('key' => 'jane')
    end

    %w[ConditionSetCreate EnvironmentCreate ProjectCreate RelationCreate ResourceActionCreate
       ResourceActionGroupCreate ResourceAttributeCreate ResourceCreate ResourceRoleCreate
       RoleCreate TenantCreate].each do |name|
      it "is left out of the description of a #{name}" do
        json = json_of(name)
        others = model(name).load(json, 'reply').to_h.except(:description)

        expect(model(name).new(**others, description: nil).dump).to eq(json.except('description'))
      end
    end

    it 'is refused where it would make a request wider, or drop a stored text' do
      expect { model('UserRoleCreate').new(role: 'editor', tenant: nil) }
        .to raise_error(ArgumentError, 'UserRoleCreate.tenant is nil. Leave it out.')
      expect { model('UserInviteCreate').new(**invite, resource_instance_id: nil) }.to raise_error(
        ArgumentError, 'UserInviteCreate.resource_instance_id is nil. Leave it out.'
      )
      expect { model('RoleCreateBulk').new(key: 'a', name: 'b', description: nil) }
        .to raise_error(ArgumentError, 'RoleCreateBulk.description is nil. Leave it out.')
    end

    it 'is not sent again if it came with a reply' do
      config = model('JwksConfig').load({ 'issuer' => nil, 'ttl' => 600 }, 'reply')

      expect(model('EnvironmentUpdate').new(jwks: config).dump).to eq('jwks' => { 'ttl' => 600 })
    end
  end

  {
    'UserRoleCreate' => { role: 'editor', tenant: ' ' },
    'UserRoleRemove' => { role: 'editor', tenant: 'acme', resource_instance: '' },
    'RoleAssignmentCreate' => { user: 'jane', role: 'editor', resource_instance: "\n" },
    'RoleAssignmentRemove' => { user: 'jane', role: 'editor', tenant: '' },
    'GroupAddRole' => { role: 'editor', resource: 'document', tenant: 'acme',
                        resource_instance: ' ' },
    'UserInviteCreate' => { email: 'a@example.com', role_id: 'r', status: 'pending',
                            tenant_id: '' },
    'UserInviteUpdate' => { email: 'a@example.com', role_id: 'r', status: 'pending',
                            tenant_id: 't', first_name: nil, key: nil, last_name: nil,
                            resource_instance_id: ' ' }
  }.each do |name, fields|
    it "refuses a blank key in a #{name}, because it says where a role applies" do
      blank = fields.select { |_, value| value&.strip&.empty? }.keys.first

      expect { model(name).new(**fields) }
        .to raise_error(ArgumentError, "#{name}.#{blank} is blank. It needs a value.")
    end
  end

  it 'refuses a blank tenant in the role of a new user too' do
    user = { key: 'jane', role_assignments: [{ role: 'editor', tenant: '' }] }

    expect { model('UserCreate').new(**user) }
      .to raise_error(ArgumentError, 'UserRoleCreate.tenant is blank. It needs a value.')
  end

  it 'keeps credentials out of the texts of a program' do
    login = model('ElementsLogin').load(json_of('ElementsLogin'), 'reply')
    key = model('ApiKeyRead').load(json_of('ApiKeyRead'), 'reply')
    webhook = model('WebhookUpdate').new(url: 'https://example.com', bearer_token: 'hidden')

    expect([login.redirect_url, login.elements_token, login.token, key.secret,
            webhook.bearer_token]).to all(eq(Permit::Secret.new('hidden')))
  end

  it 'has the values of an enum as constants' do
    status = Permit::Models::UserInviteStatus

    expect(status::PENDING).to eq('pending')
    expect(status::ALL).to eq(%w[pending approved]).and be_frozen
  end

  it 'takes a value of an enum that it does not know' do
    invite = model('UserInviteRead').load(json_of('UserInviteRead').merge('status' => 'new'), 'a')

    expect(invite.status).to eq('new')
    expect(model('ConditionSetCreate').new(key: 'a', name: 'b', type: :new).type).to eq('new')
    expect { model('ConditionSetCreate').new(key: 'a', name: 'b', type: ' ') }
      .to raise_error(ArgumentError, 'ConditionSetCreate.type is blank. It needs a value.')
  end

  it 'gives a field without a value the default of the API' do
    user = model('UserRead').load(json_of('UserRead').except('attributes'), 'reply')

    expect(user.attributes).to eq({}).and be_frozen
    expect(user.key?(:attributes)).to be(false)
    expect(model('ObjectPermissions').load({ 'permissions' => [] }, 'reply').roles).to eq([])
  end

  it 'refuses a number that the API cannot store' do
    expect { model('UserCreate').new(key: 'jane', attributes: { level: 2**64 }) }
      .to raise_error(ArgumentError, /Send it as text/)
  end
end
