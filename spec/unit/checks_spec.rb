# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Checks do
  include_context 'with a stub server'

  let(:allowed) { { allow: true } }

  # What a question says for `resource`, a Hash with String names.
  def document(**fields)
    { 'type' => 'document', 'tenant' => 'default', 'context' => { 'tenant' => 'default' } }
      .merge(fields.transform_keys(&:to_s))
  end

  describe '#check' do
    it 'asks about a type' do
      server.reply(200, allowed)

      expect(permit.check('jane', :read, 'document')).to be(true)
      expect(asked).to eq(['POST /allowed'])
      expect(sent)
        .to eq('user' => { 'key' => 'jane' }, 'action' => 'read', 'resource' => document)
    end

    it 'asks about one object, whose key can have a colon' do
      server.always { [200, allowed] }

      permit.check('jane', 'read', 'document:2026:report-7')
      expect(sent['resource']).to eq(document(key: '2026:report-7'))
      permit.check('jane', 'read', { type: 'document', key: 'report-7' })
      expect(sent['resource']).to eq(document(key: 'report-7'))
    end

    it 'sends what the caller knows about the user and the resource' do
      server.reply(200, allowed)
      permit.check({ key: 'jane', email: nil, attributes: { level: 4 } }, 'read',
                   { type: 'document', tenant: 'acme', attributes: { secret: true } })

      expect(sent['user']).to eq('key' => 'jane', 'attributes' => { 'level' => 4 })
      expect(sent['resource']).to eq(document(tenant: 'acme', attributes: { 'secret' => true },
                                              context: { 'tenant' => 'acme' }))
    end

    it 'keeps a tenant that the context of the resource names' do
      server.reply(200, allowed)
      permit.check('jane', 'read', { type: 'document', tenant: 'acme', context: { tenant: 'b' } })

      expect(sent['resource']).to eq(document(tenant: 'acme', context: { 'tenant' => 'b' }))
    end

    it 'sends a number with all its digits' do
      server.reply(200, allowed)
      permit.check({ key: 'jane', attributes: { id: (2**70) + 1 } }, 'read', 'document',
                   context: { small: -(2**70) })

      expect(server.requests.last.body)
        .to include('"id":1180591620717411303425', '"small":-1180591620717411303424')
    end

    it 'leaves out what is empty' do
      server.reply(200, allowed)
      permit.check({ key: 'jane', attributes: {} }, 'read', { type: 'document', attributes: {} },
                   context: {})

      expect(sent)
        .to eq('user' => { 'key' => 'jane' }, 'action' => 'read', 'resource' => document)
    end
  end

  describe 'the context' do
    let(:permit) do
      client(context: { app: 'web', place: { city: 'Oslo', floor: 1 }, tags: [1], none: 1 })
    end

    it 'is that of the client and of the call, merged at every depth, and the call wins' do
      server.reply(200, allowed)
      permit.check('jane', 'read', 'document',
                   context: { place: { floor: 2, room: { nr: 7 } }, tags: [2], none: nil })

      expect(sent['context']).to eq(
        'app' => 'web', 'place' => { 'city' => 'Oslo', 'floor' => 2, 'room' => { 'nr' => 7 } },
        'tags' => [2], 'none' => nil
      )
    end

    it 'is that of the client if the call has none, and the calls do not change it' do
      server.always { [200, allowed] }
      before = { 'app' => 'web', 'place' => { 'city' => 'Oslo', 'floor' => 1 }, 'tags' => [1],
                 'none' => 1 }

      permit.check('jane', 'read', 'document', context: { place: { city: 'Rome' }, app: 'cli' })
      permit.check('jane', 'read', 'document')
      expect(sent['context']).to eq(before)
    end

    it 'is that of each check in bulk_check' do
      server.reply(200, { allow: [allowed, allowed] })
      check = { user: 'jane', action: 'read', resource: 'document' }
      permit.bulk_check([{ **check, context: { app: 'a' } }, check])

      expect(sent.map { |check| check['context']['app'] }).to eq(%w[a web])
    end
  end

  describe 'the tenant' do
    let(:strict) { client(default_tenant: nil) }

    it 'is the default tenant of the client if the resource names none' do
      server.reply(200, allowed)
      client(default_tenant: 'acme').check('jane', 'read', 'document')

      expect(sent['resource']).to eq(document(tenant: 'acme', context: { 'tenant' => 'acme' }))
    end

    {
      'check' => ->(p) { p.check('jane', 'read', 'document') },
      'bulk_check' => lambda { |p|
        p.bulk_check([{ user: 'jane', action: 'read', resource: { type: 'document', tenant: 'a' } },
                      { user: 'jane', action: 'read', resource: 'document' }])
      },
      'filter_objects' => ->(p) { p.filter_objects('jane', 'read', ['document:a']) },
      'get_authorized_users' => ->(p) { p.get_authorized_users('read', 'document') },
      'check with a tenant in the context' => lambda { |p|
        p.check('jane', 'read', { type: 'document', context: { tenant: 'acme' } },
                context: { tenant: 'acme' })
      }
    }.each do |name, call|
      it "is needed for #{name} if the client has no default tenant" do
        expect { call.call(strict) }.to raise_error(
          ArgumentError, 'The resource has no tenant, and the client has no default tenant. Name ' \
                         'the tenant of the resource.'
        )
        expect(server.requests).to be_empty
      end
    end

    it 'is a header too, for a proxy in front of several PDPs' do
      server.always { [200, allowed] }

      permit.check('jane', 'read', { type: 'document', tenant: 'acme' })
      permit.check_url('jane', 'GET', 'https://a.example', tenant: 'b')
      expect(server.requests.map { |request| request.headers['x-tenant-id'] }).to eq(%w[acme b])
    end

    it 'is no header if a header cannot hold it' do
      server.always { [200, allowed] }

      ['a b', "a\nX-Other: 1", 'münchen', "a\u007f"].each do |tenant|
        permit.check('jane', 'read', { type: 'document', tenant: tenant })
        expect(server.requests.last.headers).not_to include('x-tenant-id', 'x-other')
        expect(sent['resource']['tenant']).to eq(tenant)
      end
    end
  end

  describe 'an argument that cannot be meant' do
    {
      'user is an Integer. Use a String.' => ->(p) { p.check(7, 'read', 'document') },
      'user is nil. Use a String.' => ->(p) { p.check(nil, 'read', 'document') },
      'User.key is blank. It needs a value.' => ->(p) { p.check(' ', 'read', 'document') },
      'action is blank. It needs a value.' => ->(p) { p.check('jane', '', 'document') },
      'action is nil. Use a String.' => ->(p) { p.check('jane', nil, 'document') },
      'resource is nil. Use a String.' => ->(p) { p.check('jane', 'read', nil) },
      'Resource.key is blank. It needs a value.' => ->(p) { p.check('jane', 'read', 'document:') },
      'context is nil. Use a Hash.' => ->(p) { p.check('jane', 'read', 'a', context: nil) },
      'http_method is blank. It needs a value.' =>
        ->(p) { p.check_url('jane', ' ', 'https://a', tenant: 'a') },
      'url is blank. It needs a value.' => ->(p) { p.check_url('jane', 'GET', '', tenant: 'a') },
      'tenant is blank. It needs a value.' =>
        ->(p) { p.check_url('jane', 'GET', 'https://a', tenant: '') },
      'tenant is nil. Use a String.' => lambda { |p|
        p.check_url('jane', 'GET', 'https://a', tenant: nil)
      },
      'checks is a Hash. Use an Array.' => ->(p) { p.bulk_check({ user: 'jane' }) },
      'checks[1] is a String. Use a Hash or a Permit::CheckRequest.' => lambda { |p|
        p.bulk_check([{ user: 'jane', action: 'read', resource: 'a' }, 'jane'])
      },
      'checks[0]: missing keyword: :resource' => lambda { |p|
        p.bulk_check([{ user: 'jane', action: 'read' }])
      },
      'user is not valid UTF-8.' => ->(p) { p.check("jane\xFF", 'read', 'document') },
      'a value in User.attributes is not valid UTF-8.' => lambda { |p|
        p.check({ key: 'jane', attributes: { note: "\xC3" } }, 'read', 'document')
      },
      'tenants is empty. Leave it out.' => ->(p) { p.get_user_permissions('jane', tenants: []) },
      'tenants is nil. Use an Array.' => ->(p) { p.get_user_permissions('jane', tenants: nil) },
      'resources is blank. It needs a value.' =>
        ->(p) { p.get_user_permissions('jane', resources: ['a', ' ']) },
      'resource_types is a String. Use an Array.' => lambda { |p|
        p.get_user_permissions('jane', resource_types: 'document')
      }
    }.each do |message, call|
      it "says: #{message}" do
        expect { call.call(permit) }.to raise_error(ArgumentError, message)
        expect(server.requests).to be_empty
      end
    end

    it 'is a misspelled name, which must not become a check in the default tenant' do
      expect { permit.check('jane', 'read', { type: 'document', tenants: 'acme' }) }
        .to raise_error(ArgumentError, /\Aresource has no field "tenants"\..*tenant/)
      expect(server.requests).to be_empty
    end
  end

  describe 'a name in a Hash that is no field' do
    check = { user: 'jane', action: 'read', resource: 'document' }
    {
      'of the user' => ->(p) { p.check({ key: 'jane', attribute: {} }, 'read', 'document') },
      'of the resource' => lambda { |p|
        p.check('jane', 'read', { type: 'document', tenants: 'acme' })
      },
      'of one check' => ->(p) { p.bulk_check([check, { **check, contexts: {} }]) },
      'of the resource of an object' => lambda { |p|
        p.filter_objects('jane', 'read', ['a']) { |key| { type: 'document', ident: key } }
      },
      'of a question of AuthZEN' => lambda { |p|
        p.auth_zen.evaluation(subject: { type: 'user', id: 'jane' }, action: 'read',
                              resource: { type: 'document', id: 'a', tenants: 'acme' })
      }
    }.each do |place, call|
      it "#{place} raises, and nothing is sent" do
        expect { call.call(permit) }.to raise_error(ArgumentError, /has no field "\w+"\. It has /)
        expect(server.requests).to be_empty
      end
    end
  end

  describe '#bulk_check' do
    it 'sends all checks with one request' do
      server.reply(200, { allow: [allowed, { allow: false }] })
      decisions = permit.bulk_check(
        [Permit::CheckRequest.new(user: 'jane', action: 'read', resource: 'document:a'),
         { 'user' => { key: 'jane' }, action: 'edit', resource: { type: 'document', tenant: 'b' } }]
      )

      expect(decisions).to eq([true, false])
      expect(asked).to eq(['POST /allowed/bulk'])
      expect(sent.map { |check| check['action'] }).to eq(%w[read edit])
      expect(sent.map { |check| check['resource']['tenant'] }).to eq(%w[default b])
    end

    it 'sends nothing without checks, but needs an open client' do
      expect(permit.bulk_check([])).to eq([]).and be_frozen
      expect(server.requests).to be_empty

      permit.close
      expect { permit.bulk_check([]) }.to raise_error(Permit::StateError)
    end
  end

  describe '#filter_objects' do
    let(:reports) { [+'a', +'b', +'a'] }

    it 'returns the objects that are allowed, by their place' do
      server.reply(200, { allow: [allowed, { allow: false }, allowed] })
      found = permit.filter_objects('jane', 'read', reports, context: { ip: '10.0.0.1' }) do |key|
        { type: 'report', key: key, tenant: 'acme' }
      end

      expect(found.map(&:object_id)).to eq([reports[0], reports[2]].map(&:object_id))
      expect(sent.map { |check| check['resource']['key'] }).to eq(%w[a b a])
      expect(sent.map { |check| check['context'] }).to all(eq('ip' => '10.0.0.1'))
    end

    it 'takes the objects as resources without a block' do
      server.reply(200, { allow: [{ allow: false }, allowed] })

      expect(permit.filter_objects('jane', 'read', ['document:a', { type: 'document', key: 'b' }]))
        .to eq([{ type: 'document', key: 'b' }])
      expect(sent.map { |check| check['resource']['key'] }).to eq(%w[a b])
    end

    it 'returns the objects that it asked about, also if the list changes during the call' do
      list = ['document:a', 'document:b']
      server.answer do |socket|
        list.replace(%w[document:c document:d])
        socket.write(StubServer.http(200, { allow: [allowed, { allow: false }] }))
      end

      expect(permit.filter_objects('jane', 'read', list)).to eq(['document:a'])
    end

    it 'sends nothing without objects, but checks the arguments and the client' do
      expect(permit.filter_objects('jane', 'read', [])).to eq([])
      expect(server.requests).to be_empty
      expect { permit.filter_objects(7, 'read', []) }.to raise_error(ArgumentError, /\Auser is/)
      expect { permit.filter_objects('jane', '', []) }.to raise_error(ArgumentError, /\Aaction is/)
    end

    it 'checks the context without objects too, and raises on a closed client' do
      expect { permit.filter_objects('jane', 'read', [], context: 'web') }
        .to raise_error(ArgumentError, 'context is a String. Use a Hash.')
      permit.close
      expect { permit.filter_objects('jane', 'read', []) }.to raise_error(Permit::StateError)
    end

    it 'names the object whose resource is wrong' do
      expect { permit.filter_objects('jane', 'read', ['document:a', 7]) }
        .to raise_error(ArgumentError, 'the resource of objects[1] is an Integer. Use a String.')
      expect { permit.filter_objects('jane', 'read', 'document:a') }
        .to raise_error(ArgumentError, 'objects is a String. Use an Array.')
    end
  end

  describe '#check_in_all_tenants' do
    before do
      server.always { [200, { allowed_tenants: [{ allow: true, tenant: { key: 'acme' } }] }] }
    end

    it 'sends the default tenant, and no tenant in the context of the resource' do
      expect(permit.check_in_all_tenants('jane', 'read', 'document').map(&:key)).to eq(['acme'])
      expect(asked).to eq(['POST /allowed/all-tenants'])
      expect(sent['resource']).to eq('type' => 'document', 'tenant' => 'default')
      expect(server.requests.last.headers).not_to include('x-tenant-id')
    end

    it 'needs no tenant, and sends the one that the resource names' do
      client(default_tenant: nil).check_in_all_tenants('jane', 'read', 'document')
      expect(sent['resource']).to eq('type' => 'document')

      permit.check_in_all_tenants('jane', 'read', { type: 'document', tenant: 'b' })
      expect(sent['resource']).to eq('type' => 'document', 'tenant' => 'b')
    end
  end

  describe '#check_url' do
    it 'asks about a request in a tenant' do
      server.reply(200, { allow: false })
      url = 'https://app.example.com/reports?id=7'

      expect(permit.check_url('jane', :GET, url, tenant: 'acme', context: { ip: '::1' }))
        .to be(false)
      expect(asked).to eq(['POST /allowed_url'])
      expect(sent).to eq('user' => { 'key' => 'jane' }, 'http_method' => 'GET', 'url' => url,
                         'tenant' => 'acme', 'context' => { 'ip' => '::1' })
    end

    it 'has no default for the tenant' do
      expect { permit.check_url('jane', 'GET', 'https://a.example') }
        .to raise_error(ArgumentError, 'missing keyword: :tenant')
    end
  end

  describe '#get_user_tenants' do
    it 'asks about a user' do
      server.reply(200, [{ key: 'acme', attributes: { tier: 1 } }])

      expect(permit.get_user_tenants({ key: 'jane', attributes: {} }, context: { a: 1 }))
        .to eq([Permit::Models::TenantDetails.load({ 'key' => 'acme',
                                                     'attributes' => { 'tier' => 1 } }, '')])
      expect(asked).to eq(['POST /user-tenants'])
      expect(sent).to eq('user' => { 'key' => 'jane' }, 'context' => { 'a' => 1 })
    end
  end

  describe '#get_user_permissions' do
    before { server.always { [200, {}] } }

    it 'asks for all permissions, or for some' do
      expect(permit.get_user_permissions('jane')).to eq({}).and be_frozen
      expect(asked).to eq(['POST /user-permissions'])
      expect(sent).to eq('user' => { 'key' => 'jane' })

      permit.get_user_permissions('jane', tenants: [:acme], resources: ['document:a'],
                                          resource_types: ['document'], context: { a: 1 })
      expect(sent).to eq('user' => { 'key' => 'jane' }, 'tenants' => ['acme'],
                         'resources' => ['document:a'], 'resource_types' => ['document'],
                         'context' => { 'a' => 1 })
    end
  end

  describe '#get_authorized_users' do
    it 'asks about a resource in its tenant' do
      server.reply(200, { resource: 'document:*', tenant: 'default', users: {} })

      expect(permit.get_authorized_users('read', 'document').users).to eq({})
      expect(asked).to eq(['POST /authorized_users'])
      expect(sent).to eq('action' => 'read', 'resource' => document)
    end
  end

  describe 'the role assignments of the PDP container' do
    let(:row) { { user: 'jane', role: 'viewer', tenant: 'acme', resource_instance: 'document:a' } }

    it 'come in pages, with filters' do
      server.reply(200, [row])
      page = permit.get_local_role_assignments(
        user: 'jane', role: 'viewer', tenant: 'acme', resource: 'document',
        resource_instance: 'document:a', page: 2, per_page: 10
      )

      expect(page.items.first).to have_attributes(user: 'jane', resource_instance: 'document:a')
      expect(page.total_count).to be_nil
      expect(asked).to contain_exactly(start_with('GET /local/role_assignments?'))
      expect(URI.decode_www_form(asked.first[/\?(.*)/, 1]).to_h).to eq(
        'user' => 'jane', 'role' => 'viewer', 'tenant' => 'acme', 'resource' => 'document',
        'resource_instance' => 'document:a', 'page' => '2', 'per_page' => '10'
      )
    end

    it 'come from all pages too' do
      [[row] * 2, [row], []].each { |rows| server.reply(200, rows) }

      expect(permit.get_all_local_role_assignments(tenant: 'acme', per_page: 2).to_a.size).to eq(3)
      expect(asked).to all(include('tenant=acme', 'per_page=2'))
    end

    it 'refuse a filter that is nil or blank, which would list everything' do
      expect { permit.get_local_role_assignments(user: nil) }
        .to raise_error(ArgumentError, /\Auser is/)
      expect { permit.get_all_local_role_assignments(tenant: ' ') }
        .to raise_error(ArgumentError, 'tenant is blank. It needs a value.')
    end
  end

  describe '#get_scope' do
    it 'is the scope of the settings, without a request' do
      expect(permit.get_scope).to eq(Permit::Scope.new(project: 'default', environment: 'dev'))
      expect(permit.with_scope('other').get_scope)
        .to eq(Permit::Scope.new(project: 'other', environment: nil))
      expect(server.requests).to be_empty
    end

    it 'is that of the API key else, which is asked for once' do
      server.reply(200, { organization_id: 'o', project_id: 'p', environment_id: 'e' })
      permit = Permit::Client.new(api_key: 'permit_key_of_a_spec', api_url: server.url)

      expect([permit.get_scope, permit.get_scope])
        .to all(eq(Permit::Scope.new(project: 'p', environment: 'e')))
      expect(asked).to eq(['GET /v2/api-key/scope'])
    end
  end

  it 'gives a client with another time limit the same checks' do
    server.stall(1)

    expect { permit.with_timeout(0.1).check('jane', 'read', 'document') }
      .to raise_error(Permit::TimeoutError)
  end
end
