# frozen_string_literal: true

require 'json'
require 'pp'
require 'yaml'

RSpec.describe Permit::Model do
  # A model as the generated ones are. The names of `required` are required keywords.
  def define(name, fields, required: [])
    model = Class.new(described_class)
    model.const_set(:FIELDS, fields.freeze)
    fields.each_key { |field| model.define_method(field) { read(field) } }
    if required.any?
      model.class_eval(<<~RUBY, __FILE__, __LINE__ + 1)
        # def initialize(role:, user:, **) = super
        def initialize(#{required.join(':, ')}:, **) = super
      RUBY
    end
    stub_const("Models::#{name}", model)
  end

  def field(wire, type = 'TEXT', **rules)
    type = internal('Types').const_get(type) if type.is_a?(String)
    internal('Field').of(wire, type, **rules)
  end

  def nested(name) = internal('Types').model { Models.const_get(name) }

  before do
    stub_const('Models', Module.new)
    define('Change', {
             email: field('email', null: :clears, redacted: true),
             name: field('name'),
             notes: field('notes', null: :left_out),
             attributes: field('attributes', 'STORED', redacted: true),
             object_key: field('object', refuses: [:blank])
           })
    define('Grant', {
             role: field('role', required: true),
             user: field('user', null: :clears, required: true),
             invite: field('invite', null: :always),
             place: field('place', null: :if_left_out),
             change: field('change', nested('Change'))
           }, required: %i[role user])
    define('Record', {
             key: field('key', required: true),
             since: field('since', 'TIME', required: true, nullable: true),
             attributes: field('attributes', 'ANY', default: {}.freeze, redacted: true),
             token: field('token', 'SECRET'),
             parent: field('parent', nested('Record')),
             parts: field('parts', internal('Types').list(nested('Record')))
           })
  end

  let(:reply) { { 'key' => 'jane', 'since' => nil } }

  def load(json) = Models::Record.load(json, 'user')

  describe 'a field' do
    it 'has a value, or is nil, or was not given' do
      change = Models::Change.new(name: 'a', email: nil)

      expect(change).to have_attributes(name: 'a', email: nil, attributes: nil)
      expect([change.key?(:email), change.key?('name'),
              change.key?(:notes)]).to eq([true, true, false])
      expect(change.dump).to eq('name' => 'a', 'email' => nil)
    end

    it 'counts as not given if it is UNSET' do
      expect(Models::Change.new(name: Permit::UNSET).to_h).to eq({})
    end

    it 'has another name on the wire if Ruby needs that' do
      expect(Models::Change.new(object_key: 'a').dump).to eq('object' => 'a')
    end

    it 'has a value of its type that is not refused' do
      expect { Models::Change.new(name: 7) }
        .to raise_error(ArgumentError, 'Change.name is an Integer. Use a String.')
      expect { Models::Change.new(object_key: '') }
        .to raise_error(ArgumentError, 'Change.object_key is blank. It needs a value.')
    end
  end

  describe 'nil in a request' do
    it 'is refused where it has no meaning' do
      expect { Models::Change.new(name: nil) }
        .to raise_error(ArgumentError, 'Change.name is nil. Leave it out.')
      expect { Models::Grant.new(role: nil, user: nil) }
        .to raise_error(ArgumentError, 'Grant.role is nil. It needs a value.')
    end

    it 'is left out where the API reads nothing' do
      change = Models::Change.new(notes: nil)

      expect(change.dump).to eq({})
      expect(change.key?(:notes)).to be(false)
    end

    it 'is sent for a field that the API always needs, also if the caller does not name it' do
      expect(Models::Grant.new(role: 'a', user: nil).dump)
        .to eq('role' => 'a', 'user' => nil, 'invite' => nil, 'place' => nil)
      expect(Models::Grant.new(role: 'a', user: 'b', invite: 'c', place: 'd').dump)
        .to eq('role' => 'a', 'user' => 'b', 'invite' => 'c', 'place' => 'd')
    end

    it 'is refused for a field that the API gets as null only if the caller leaves it out' do
      expect { Models::Grant.new(role: 'a', user: 'b', place: nil) }
        .to raise_error(ArgumentError, 'Grant.place is nil. Leave it out.')
      expect(Models::Grant.new(role: 'a', user: 'b', place: Permit::UNSET).dump)
        .to include('place' => nil)
    end
  end

  it 'sends the default of a field that the API always needs, and of no other field' do
    define('Rule', { strict: field('strict', 'BOOLEAN', default: false, sends_default: true),
                     tags: field('tags', 'ANY', default: []) })
    define('Rules', { rule: field('rule', nested('Rule')) })

    expect(Models::Rule.new.dump).to eq('strict' => false)
    expect(Models::Rule.new.key?(:strict)).to be(false)
    expect(Models::Rule.new(strict: true).dump).to eq('strict' => true)
    expect(Models::Rules.new(rule: {}).dump).to eq('rule' => { 'strict' => false })
  end

  describe 'a required field' do
    it 'is a required keyword' do
      expect { Models::Grant.new(role: 'a') }
        .to raise_error(ArgumentError, 'missing keyword: :user')
    end

    it 'cannot be UNSET' do
      expect { Models::Grant.new(role: 'a', user: Permit::UNSET) }
        .to raise_error(ArgumentError, 'Grant.user is missing.')
    end
  end

  describe 'an unknown field' do
    it 'raises, and the message lists the fields' do
      expect { Models::Change.new(mail: 'a') }.to raise_error(
        ArgumentError,
        'Change has no field "mail". It has email, name, notes, attributes, object_key.'
      )
    end

    it 'raises with the right name for the one on the wire' do
      expect { Models::Change.new(object: 'a') }
        .to raise_error(ArgumentError, 'Change has no field "object". Use object_key.')
    end
  end

  describe '.from' do
    def from(value, model = Models::Grant) = model.from(value, 'grants[1]')

    it 'takes a Hash with Symbol or String names' do
      expect(from({ role: 'a', user: 'b' })).to eq(Models::Grant.new(role: 'a', user: 'b'))
      expect(from({ 'role' => 'a', user: 'b' })).to eq(Models::Grant.new(role: 'a', user: 'b'))
    end

    it 'takes the model itself, but no other one' do
      grant = Models::Grant.new(role: 'a', user: 'b')

      expect(from(grant)).to equal(grant)
      expect { from(grant, Models::Change) }
        .to raise_error(ArgumentError,
                        'grants[1] is a Models::Grant. Use a Hash or a Models::Change.')
    end

    it 'makes the models inside from Hashes too' do
      expect(from({ role: 'a', user: 'b', change: { email: nil } }).dump)
        .to eq('role' => 'a', 'user' => 'b', 'invite' => nil, 'place' => nil,
               'change' => { 'email' => nil })
    end

    {
      nil => 'grants[1] is nil. Use a Hash or a Models::Grant.',
      'a' => 'grants[1] is a String. Use a Hash or a Models::Grant.',
      {} => 'grants[1]: missing keyword: :role, :user',
      { role: 'a' } => 'grants[1]: missing keyword: :user',
      { 'role' => 'a', role: 'b' } => 'grants[1] has the name "role" twice.',
      { 1 => 2 } => 'a name in grants[1] is an Integer. Use a String.',
      { "a\n" => 1 } =>
        'grants[1] has no field "a\\n". It has role, user, invite, place, change.'
    }.each do |value, message|
      it "refuses #{value.inspect}" do
        expect { from(value) }.to raise_error(ArgumentError, message)
      end
    end
  end

  describe '.load' do
    it 'reads the fields that it has, and skips the others' do
      record = load(reply.merge('since' => '2026-01-02T03:04:05', 'new' => { 'a' => 1 }))

      expect(record).to have_attributes(key: 'jane', since: Time.utc(2026, 1, 2, 3, 4, 5))
      expect(record.key?(:new)).to be(false)
    end

    it 'gives the default for a field that is missing or null, and key? tells' do
      without = load(reply)
      with_null = load(reply.merge('attributes' => nil))

      expect([without.attributes, with_null.attributes]).to eq([{}, {}])
      expect([without.key?(:attributes), with_null.key?(:attributes)]).to eq([false, true])
      expect(without.parent).to be_nil
    end

    it 'reads models inside' do
      record = load(reply.merge('parts' => [reply.merge('key' => 'a')], 'parent' => reply))

      expect(record.parts.map(&:key)).to eq(['a'])
      expect(record.parent.key).to eq('jane')
    end

    {
      [] => 'user is an Array',
      nil => 'user is null',
      { 'since' => nil } => 'user.key is missing',
      { 'key' => 'a' } => 'user.since is missing',
      { 'key' => nil, 'since' => nil } => 'user.key is null',
      { 'key' => 7, 'since' => nil } => 'user.key is an Integer',
      { 'key' => 'a', 'since' => 'hidden' } => 'user.since is no time',
      { 'key' => 'a', 'since' => nil, 'parts' => [{}] } => 'user.parts[0].key is missing'
    }.each do |json, message|
      it "refuses #{json.inspect}" do
        expect { load(json) }.to raise_error(internal('Malformed'), message)
      end
    end
  end

  it 'cannot change, at any depth, and leaves the Hash of the caller alone' do
    attributes = { tags: ['a'] }
    change = Models::Change.new(attributes: attributes)
    attributes[:tags] << 'b'

    expect(change.attributes).to eq('tags' => ['a'])
    expect([change, change.attributes, change.attributes['tags']]).to all(be_frozen)
    expect(change.to_h).to eq(attributes: { 'tags' => ['a'] })
  end

  describe '#to_h' do
    it 'has the fields that were given, with a Hash for a model inside' do
      grant = Models::Grant.new(role: 'a', user: nil, change: { name: 'b' })
      record = load(reply.merge('parts' => [reply]))

      expect(grant.to_h).to eq(role: 'a', user: nil, change: { name: 'b' })
      expect(record.to_h).to eq(key: 'jane', since: nil, parts: [{ key: 'jane', since: nil }])
      expect(Models::Grant.from(grant.to_h, 'grant')).to eq(grant)
    end
  end

  describe 'JSON' do
    let(:change) do
      Models::Change.new(attributes: { a: ['shown'] }, email: nil, object_key: 'b')
    end
    let(:json) { { 'attributes' => { 'a' => ['shown'] }, 'email' => nil, 'object' => 'b' } }

    it 'has the fields that were given, with the names of the API' do
      expect(change.as_json).to eq(json)
      expect(JSON.parse(change.to_json)).to eq(json)
      expect(Models::Change.new.to_json).to eq('{}')
    end

    it 'has the models inside, and those in an Array or a Hash' do
      grant = Models::Grant.new(role: 'a', user: nil, change: change)
      wanted = { 'role' => 'a', 'user' => nil, 'change' => json }

      expect(JSON.parse(JSON.generate([grant]))).to eq([wanted])
      expect(JSON.parse(JSON.pretty_generate(grants: [grant]))).to eq('grants' => [wanted])
      expect(load(reply.merge('parts' => [reply])).as_json).to eq(reply.merge('parts' => [reply]))
    end

    it 'has a time as the API writes it, and nil where the reply has null' do
      record = load(reply.merge('since' => '2026-01-02T03:04:05.5'))

      expect(record.as_json).to eq('key' => 'jane', 'since' => '2026-01-02T03:04:05.500000Z')
      expect(load(reply).as_json).to eq(reply)
    end

    it 'has a mark in place of a credential, also inside' do
      record = load(reply.merge('token' => 'hidden', 'parts' => [reply.merge('token' => 'hidden')]))

      expect(record.to_json).not_to include('hidden')
      expect(record.as_json['token']).to eq('[REDACTED]')
      expect(record.as_json['parts'].first['token']).to eq('[REDACTED]')
    end

    it 'takes the options that Rails gives to as_json, and does not use them' do
      expect(change.as_json(only: [:email])).to eq(json)
    end
  end

  describe 'a pattern' do
    it 'reads the fields that were given' do
      case load(reply)
      in { key: String => key, **rest } then expect([key, rest]).to eq(['jane', { since: nil }])
      end
    end

    it 'does not match a field that was not given' do
      expect(load(reply)).not_to(satisfy { |record| record in { parent: nil } })
    end
  end

  describe '#with' do
    it 'gives a copy with other values' do
      change = Models::Change.new(name: 'a', email: 'b')

      expect(change.with(email: nil).dump).to eq('name' => 'a', 'email' => nil)
      expect(change.with(name: Permit::UNSET).dump).to eq('email' => 'b')
      expect(change.email).to eq('b')
      expect(Models::Grant.new(role: 'a',
                               user: 'b').with(user: nil).to_h).to eq(
                                 role: 'a', user: nil
                               )
    end

    it 'works on a reply with null in it' do
      expect(load(reply).with(key: 'a')).to be_a(Models::Record).and have_attributes(key: 'a')
    end

    it 'has the rules of a new model' do
      expect { Models::Change.new.with(name: nil) }.to raise_error(ArgumentError, /is nil/)
      expect { Models::Change.new.with(age: 'a') }.to raise_error(ArgumentError, /no field "age"/)
    end
  end

  describe 'equality' do
    it 'is that of the class and the given fields' do
      change = Models::Change.new(name: 'a', email: 'b')

      expect(change).to eq(Models::Change.new(email: 'b', name: 'a'))
      expect(change).not_to eq(Models::Change.new(name: 'a'))
      expect(change).not_to eq(change.to_h)
      expect(Models::Change.new(email: nil)).not_to eq(Models::Change.new)
    end

    it 'is not that of another class with the same fields' do
      define('Other', Models::Change::FIELDS)

      expect(Models::Change.new(name: 'a')).not_to eq(Models::Other.new(name: 'a'))
    end

    it 'lets a model be the key of a Hash' do
      changes = Array.new(2) { Models::Change.new(attributes: { a: [1] }) }
      decimal = Models::Change.new(attributes: { a: [1.0] })

      expect(changes.uniq.size).to eq(1)
      expect(decimal == changes[0]).to be(true)
      expect(decimal.eql?(changes[0])).to be(false)
    end
  end

  describe 'a printed form' do
    let(:change) do
      Models::Change.new(attributes: { a: 'hidden' }, email: nil, name: 'open')
    end

    it 'has a mark in place of credentials and personal data, but shows nil' do
      expect(change.inspect)
        .to eq('#<Models::Change attributes=[REDACTED], email=nil, name="open">')
      expect(load(reply.merge('token' => 'hidden')).inspect)
        .to eq('#<Models::Record key="jane", since=nil, token=[REDACTED]>')
      expect(Models::Change.new.inspect).to eq('#<Models::Change>')
    end

    it 'has the mark for a model inside too' do
      grant = Models::Grant.new(role: 'a', user: nil, change: change)
      printed = [grant.inspect, grant.to_s, PP.pp([grant], +'')].join

      expect(printed).to include('[REDACTED]')
      expect(printed).not_to include('hidden')
    end

    it 'does not have a credential in any form that a tool makes of the variables' do
      record = load(reply.merge('token' => 'hidden'))

      expect(record.to_yaml).not_to include('hidden')
      expect { Marshal.dump(record) }.to raise_error(TypeError, /cannot be stored/)
      expect(record.token.reveal).to eq('hidden')
    end
  end

  it 'does not send null that came with a reply' do
    define('Both', { a: field('a'), b: field('b'), c: field('c', null: :clears) })
    both = Models::Both.load({ 'a' => nil, 'b' => 'x', 'c' => nil }, 'both')

    expect(both).to have_attributes(a: nil, c: nil)
    expect(both.dump).to eq('b' => 'x')
    expect(both.with(b: 'y').dump).to eq('b' => 'y')
    expect(both.with(c: nil).dump).to eq('b' => 'x', 'c' => nil)
  end
end
