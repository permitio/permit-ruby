# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::RoleAssignments do
  include_context 'with a stub server'

  let(:assignments) { permit.role_assignments }
  let(:assigned) { reply_for('roleAssignments.assign/all') }
  let(:jane) { { user: 'jane', role: 'editor', tenant: 'acme' } }

  describe '#assign' do
    it 'refuses a nil resource instance instead of assigning the role in the whole tenant' do
      expect { assignments.assign(**jane, resource_instance: nil) }
        .to raise_error(ArgumentError,
                        'RoleAssignmentCreate.resource_instance is nil. Leave it out.')
      expect(server.requests).to be_empty
    end

    it 'is sent again while the API is still at work on the first request' do
      server.drop
      server.reply(409)
      server.reply(200, assigned)

      expect(client(max_backoff: 0).role_assignments.assign(**jane).role).to eq('editor')
      expect(asked).to eq(['POST /v2/facts/default/dev/role_assignments'] * 3)
    end

    it 'raises for a conflict with another call' do
      server.reply(409)

      expect { assignments.assign(**jane) }.to raise_error(Permit::ConflictError)
      expect(server.requests.size).to eq(1)
    end

    it 'does not repeat an assignment of the membership role, also if a Symbol names it' do
      server.reply(503)

      expect { assignments.assign(**jane, role: :__role_tenant_association) }
        .to raise_error(Permit::ServerError)
      expect(server.requests.size).to eq(1)
    end
  end

  describe '#bulk_assign' do
    it 'takes a Symbol for what happens to a missing user' do
      server.reply(200, { assignments_created: 0 })

      expect(assignments.bulk_assign([jane], missing_users: :ignore).assignments_created).to eq(0)
      expect(asked).to eq(['POST /v2/facts/default/dev/role_assignments/bulk' \
                           '?missing_user_policy=ignore'])
    end

    it 'refuses to leave open what happens to a missing user' do
      expect { assignments.bulk_assign([jane], missing_users: nil) }
        .to raise_error(ArgumentError, 'missing_users is nil. Use a String.')
      expect { assignments.bulk_assign([jane], missing_users: ' ') }
        .to raise_error(ArgumentError, 'missing_users is blank. It needs a value.')
      expect(server.requests).to be_empty
    end

    it 'names the assignment that is not valid, and sends none' do
      expect { assignments.bulk_assign([jane, { user: 'joe' }]) }
        .to raise_error(ArgumentError, 'assignments[1]: missing keyword: :role')
      expect(server.requests).to be_empty
    end
  end

  it 'leaves it to the API to refuse an empty list of assignments' do
    2.times { server.reply(400, { message: 'No operations requested' }) }

    %i[bulk_assign bulk_unassign].each do |name|
      expect { assignments.public_send(name, []) }
        .to raise_error(Permit::ApiError, /status 400.*No operations requested/)
    end
    expect(server.requests.map(&:body)).to eq(['[]'] * 2)
  end

  describe '#list' do
    it 'filters by one key as by a list with one key' do
      2.times { server.reply(200, []) }
      assignments.list(user: 'jane', role: :editor, tenant: 'acme')
      assignments.list(user: ['jane'], role: [:editor], tenant: ['acme'])

      expect(asked).to eq(['GET /v2/facts/default/dev/role_assignments' \
                           '?role=editor&tenant=acme&user=jane&page=1'] * 2)
    end
  end

  describe 'the iterators' do
    it 'never ask for more than 1000 items at once' do
      2.times { server.reply(200, { data: [] }) }
      assignments.all(per_page: 5000).to_a
      assignments.all_detailed(per_page: 5000).to_a

      expect(asked).to all end_with('?page=1&per_page=1000')
    end
  end
end
