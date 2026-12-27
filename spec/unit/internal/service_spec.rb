# frozen_string_literal: true

require 'support/error_helpers'
require 'support/service_helpers'

RSpec.describe 'Permit::Internal::Service' do
  include ErrorHelpers

  include_context 'with a stub server'

  let(:jane) { reply_for('users.get/all') }
  let(:role) { reply_for('roles.get/all') }

  def refuse(text) = raise_error(ArgumentError, text)

  describe 'the body of a call' do
    it 'can be keywords, a Hash or a model' do
      3.times { server.reply(200, jane) }
      permit.users.create(key: 'jane', email: 'j@example.com')
      permit.users.create({ 'key' => 'jane', email: 'j@example.com' })
      permit.users.create(Permit::Models::UserCreate.new(key: 'jane', email: 'j@example.com'))

      expect(server.requests.map { |request| JSON.parse(request.body) })
        .to all eq('key' => 'jane', 'email' => 'j@example.com')
    end

    it 'cannot be both a Hash and keywords' do
      expect { permit.users.create({ key: 'jane' }, email: 'canary', first_name: 'x') }
        .to refuse('Give user as one Hash or as keywords, not both: email, first_name.')
    end

    it 'cannot be missing, wrong or nil' do
      expect { permit.users.create }.to refuse('user: missing keyword: :key')
      expect { permit.users.create(nil) }.to refuse(/\Auser is nil/)
      expect { permit.users.create(key: 'jane', mail: 'x') }
        .to refuse(/\Auser has no field "mail"/)
    end

    it 'can be a list, whose errors name the place' do
      server.reply(204)
      permit.users.bulk_create([{ key: 'jane' }, Permit::Models::UserCreate.new(key: 'joe')])

      expect(sent).to eq('operations' => [{ 'key' => 'jane' }, { 'key' => 'joe' }])
      expect { permit.users.bulk_create([{ key: 'jane' }, { key: 5 }]) }
        .to refuse(/\AUserCreate\.key is an Integer/)
      expect { permit.users.bulk_delete(['jane', nil]) }.to refuse(/\Ausers\[1\] is nil/)
    end
  end

  describe 'a list' do
    it 'refuses a filter that would ask for more than was meant' do
      list = permit.role_assignments

      expect { list.list(tenant: nil) }.to refuse(/\Atenant is nil/)
      expect { list.list(user: []) }.to refuse(/\Auser is empty/)
      expect { list.list(tenants: 'acme') }.to refuse('unknown keyword: :tenants')
      expect { permit.api_keys.list(project: nil) }.to refuse(/\Aproject is nil/)
    end

    it 'refuses a page or a size that is no Integer from 1' do
      expect { permit.roles.list(page: nil) }.to refuse('page is nil. Use an Integer from 1.')
      expect { permit.roles.list(page: 0) }.to refuse(/\Apage is 0/)
      expect { permit.roles.list(per_page: '5') }.to refuse(/\Aper_page is a String/)
    end

    it 'has filters by attribute' do
      server.reply(200, [])
      permit.roles.list(attributes: { region: 'eu' })

      expect(asked.first).to include('attr_region=eu')
    end
  end

  describe 'all entries of a list' do
    it 'come from as many pages as there are, of the largest size' do
      pages = [[role], [role.merge('key' => 'b')], []]
      server.always { |request| [200, pages[request.target[/page=(\d)/, 1].to_i - 1]] }

      expect(permit.roles.all.map(&:key)).to eq([role['key'], 'b'])
      expect(asked).to eq((1..3).map do |page|
        "GET /v2/schema/default/dev/roles?page=#{page}&per_page=100"
      end)
    end

    it 'end if the server ignores the number of the page' do
      server.always { [200, [role]] }

      expect(permit.roles.all.map(&:key)).to eq([role['key']])
    end

    it 'can start at another page, and with a size' do
      server.reply(200, [])
      permit.roles.all(page: 7, per_page: 20).to_a

      expect(asked).to eq(['GET /v2/schema/default/dev/roles?page=7&per_page=20'])
    end

    it 'refuse a wrong argument before the loop' do
      expect { permit.roles.all(page: 0) }.to refuse(/\Apage is 0/)
      expect { permit.users.all(role: nil) }.to refuse(/\Arole is nil/)
      expect { permit.tenants.all_tenant_users(' ') }.to refuse(/\Atenant_id is blank/)
    end
  end

  describe 'a session token' do
    let(:request) { reply_for('elements.getAccessRequest/all') }

    def read(token)
      permit.elements.get_access_request('config', 'request', elements_token: token)
    end

    it 'takes the place of the API key' do
      server.reply(200, request)
      server.reply(200, request)
      read('a-token')
      read(Permit::Secret.new('a-token'))

      expect(server.requests.map { |sent| sent.headers['authorization'] })
        .to eq(['Bearer a-token'] * 2)
    end

    ["canary\n", "canary\r\nX: y", ' ', '', "can\u00E9ry"].each do |token|
      it "is refused without quoting it if it is #{token.inspect}" do
        text = 'elements_token is blank, or has a character that a header cannot hold.'

        expect(everything_in(error_of { read(token) })).to include(text)
        expect(everything_in(error_of { read(token) })).not_to include('canary')
      end
    end

    it 'cannot be nil' do
      expect { read(nil) }.to refuse('elements_token is nil. Use a String.')
    end

    it 'is in no error' do
      server.reply(400, { message: 'The token a-canary-token is old.', id: 'a-canary-token' })

      expect(everything_in(error_of { read('a-canary-token') })).not_to include('canary')
    end
  end

  describe 'a wait for a result' do
    # What `wait:` adds to the query of a call for which 0 has a meaning, and of one for which not.
    def queries(wait)
      server.always { [422, ''] }
      error_of { permit.environments.get_copy_result('p', 'e', 'task', wait: wait) }
      error_of { permit.policy_guards.associate_project('s', wait: wait, project_id: 'p') }
      asked.last(2).map { |line| line[/\?.*/] }
    end

    it 'is sent in seconds' do
      expect(queries(1.5)).to eq(['?wait=1.5'] * 2)
      expect(queries(0)).to eq(['?wait=0', nil])
      expect(queries(Permit::UNSET)).to eq([nil, nil])
    end

    it 'adds to the time limit of the call' do
      server.stall(5)
      environments = permit.with_timeout(0.1).environments

      expect { environments.get_copy_result('p', 'e', 'task', wait: 0.2) }
        .to raise_error(Permit::TimeoutError, / within 0\.3 s\./)
    end

    it 'is refused above a minute and below 0' do
      expect { permit.environments.get_copy_result('p', 'e', 'task', wait: 61) }
        .to refuse('wait is 61. Use 0 to 60 seconds.')
      expect { permit.environments.get_copy_result('p', 'e', 'task', wait: -1) }
        .to refuse('wait is -1. Use a number of seconds from 0.')
    end
  end

  it 'does not print what it holds' do
    expect(permit.users.inspect).to eq('#<Permit::Services::Users>')
  end
end
