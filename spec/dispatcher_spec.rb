# frozen_string_literal: true

require 'support/cases'
require 'support/service_helpers'

# The shared cases prove what the dispatcher can do. Here is what it refuses: something unknown in a
# case would otherwise be left out, and the case would prove less than it says.
RSpec.describe Dispatcher do
  include_context 'with a stub server'

  let(:jane) { { 'path' => { 'user_id' => 'jane' } } }

  after { expect(server.requests).to be_empty } # rubocop:disable RSpec/ExpectInHook -- for each one

  {
    'a method' => ['users.find', {}],
    'an argument in the path' => ['users.get', { 'path' => { 'user_id' => 'jane', 'at' => 'a' } }],
    'a missing argument' => ['users.get', {}],
    'an argument in another place' => ['users.get', { 'body' => { 'user_id' => 'jane' } }],
    'a token' => ['users.get', { 'path' => { 'user_id' => 'jane' }, 'token' => 'a' }],
    'a filter' => ['users.list', { 'query' => { 'name' => 'jane' } }],
    'a filter by attribute' => ['users.list', { 'query' => { 'attr_team' => 'a' } }],
    'a field' => ['users.create', { 'body' => { 'key' => 'jane', 'nick' => 'j' } }],
    'a mark' => ['users.create', { 'body' => { 'key' => { '$text' => 'jane' } } }]
  }.each do |what, (name, args)|
    it "refuses #{what} that the spec kit does not have" do
      expect { described_class.dispatch(permit, name, args) }
        .to raise_error(described_class::WrongRequest)
    end
  end

  it 'refuses a form, a view and an iterator that the SDK does not have' do
    unsupported = raise_error(described_class::Unsupported)

    expect { described_class.dispatch(permit, 'users.get', jane, form: 'block') }.to unsupported
    expect { described_class.derive(permit, 'api_key' => 'other') }.to unsupported
    expect { described_class.iterate(permit, 'users.get', jane) }.to unsupported
  end

  it 'has the wait only on the services that have it' do
    waiting = described_class.derive(client(facts_via_pdp: true), 'wait_for_sync' => { 'ms' => 1 })
    unsupported = raise_error(described_class::Unsupported)

    expect { described_class.dispatch(waiting, 'permit.getScope', {}) }.to unsupported
    expect { described_class.dispatch(waiting, 'roles.list', {}) }.to unsupported
    expect { described_class.derive(waiting, 'timeout_ms' => 500) }.to unsupported
  end

  it 'refuses settings that the SDK or the spec kit does not have' do
    key = { 'api_key' => 'permit_key_of_a_spec' }
    waits = { 'attempts' => 2, 'backoff_ms' => 10 }

    expect { described_class.open(key.merge('proxy' => 'http://localhost')) }
      .to raise_error(described_class::Unsupported)
    expect { described_class.open(key.merge('retry' => waits.merge('jitter' => 1))) }
      .to raise_error(described_class::WrongRequest)
  end

  it 'refuses a case with a key that it does not know' do
    row = { 'id' => 'users.get/new', 'do' => 'users.get', 'args' => jane, 'twice' => true }
    test = Cases::Case.new(row: row, secrets: {}, reasons: {})

    expect { Cases::Play.new(test, {}, nil) }.to raise_error(/unknown keys twice/)
  end

  it 'refuses to pick no case at all' do
    expect { Cases.picked(['nobody.']) }.to raise_error('CASES=nobody. picks no case')
  end

  it 'notices if the SDK changes an object of the caller' do
    args = { 'body' => { 'key' => 'jane' } }
    call = described_class::Arguments.new(described_class::OPERATIONS['users.create'], args, nil)
    careless = Class.new { def create(user) = user[:key] = 'other' }.new

    expect(call.again).to eq(args)
    call.pass(careless, 'create')
    expect(call.again).not_to eq(args)
  end

  it 'skips no case that does not exist' do
    expect(Cases::NULL_LEFT_OUT - Cases.all.map(&:id)).to eq([])
  end
end
