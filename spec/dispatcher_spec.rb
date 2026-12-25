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
    'a mark' => ['users.create', { 'body' => { 'key' => { '$text' => 'jane' } } }],
    'data without an object' => ['users.create', { 'body' => { 'key' => { '$data' => 'jane' } } }]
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

  it 'opens a client with the certificates of a file' do
    settings = { 'api_key' => 'permit_key_of_a_spec', 'ca_file' => '/no/such/file.pem' }

    expect { described_class.open(settings) }.to raise_error(ArgumentError, /\Aca_file /)
  end

  # The names in it are names, also those that look like a mark. Its values can have marks.
  it 'reads an object that looks like a mark' do
    given = { 'a' => { '$data' => { '$int' => 'x' } },
              'b' => [{ '$data' => { '$secret' => { '$int' => '7' }, 'c' => nil } }] }

    expect(described_class::Values.plain(given))
      .to eq('a' => { '$int' => 'x' }, 'b' => [{ '$secret' => 7, 'c' => nil }])
  end

  it 'gives a null to the SDK, which decides what to do with it' do
    args = { 'body' => { 'key' => 'jane', 'email' => nil } }
    call = described_class::Arguments.new(described_class::OPERATIONS['users.create'], args, nil)
    taken = Class.new { def create(user) = user }.new

    expect(call.pass(taken, 'create')).to eq(key: 'jane', email: nil)
  end

  it 'refuses a case with a key that it does not know' do
    row = { 'id' => 'users.get/new', 'do' => 'users.get', 'args' => jane, 'twice' => true }
    test = Cases::Case.new(row: row, secrets: {})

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

  describe 'a case whose null the SDK leaves out' do
    def problems(given, *bodies)
      requests = bodies.map { |body| { 'body' => JSON.generate(body) } }
      Cases.problems_without_null(given, requests)
    end

    it 'exists' do
      expect(Cases::NULL_LEFT_OUT - Cases.all.map(&:id)).to eq([])
    end

    it 'has one request with everything but the null' do
      given = { 'key' => 'a', 'new' => { 'name' => 'b', 'text' => nil } }

      expect(problems(given, { 'key' => 'a', 'new' => { 'name' => 'b' } })).to eq([])
      expect(problems([given], { 'operations' => [{ 'key' => 'a', 'new' => { 'name' => 'b' } }] }))
        .to eq([])
    end

    it 'fails if the SDK sends the null, leaves out more, or sends nothing' do
      given = { 'key' => 'a', 'name' => 'b', 'text' => nil }

      expect(problems(given, given)).to contain_exactly(start_with('The body is '))
      expect(problems(given, { 'key' => 'a' })).to contain_exactly(start_with('The body is '))
      expect(problems(given)).to eq(['0 requests and not one'])
    end
  end
end
