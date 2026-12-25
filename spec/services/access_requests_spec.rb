# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::AccessRequests do
  include_context 'with a stub server'

  let(:place) { { config: 'c', user: 'dana', tenant: 'acme' } }

  describe '#approve' do
    it 'refuses another role than that of the request' do
      message = 'review has a role, and approving gives the role of the request. Change that ' \
                'first with permit.elements.update_access_request_reviewer.'
      review = Permit::Models::AccessRequestReview.new(role: 'admin')

      expect { permit.access_requests.approve('r', review, **place) }
        .to raise_error(ArgumentError, message)
      expect { permit.access_requests.approve('r', role: 'admin', **place) }
        .to raise_error(ArgumentError, message)
      expect(server.requests).to be_empty
    end
  end

  describe '#create' do
    it 'keeps the tenant of the call apart from the tenant in the details' do
      server.reply(200, reply_for('accessRequests.create/all'))
      details = { tenant: 'other', role: 'editor' }
      permit.access_requests.create(details: details, reason: 'a report', **place)

      expect(asked).to eq(['POST /v2/facts/default/dev/access_requests/c/user/dana/tenant/acme'])
      expect(sent).to eq('access_request_details' => { 'tenant' => 'other', 'role' => 'editor' },
                         'reason' => 'a report')
    end
  end

  describe '#cancel' do
    it 'refuses a call without the user that it acts as' do
      expect { permit.access_requests.cancel('r', **place, user: nil) }
        .to raise_error(ArgumentError, 'user_id is nil. Use a String.')
      expect(server.requests).to be_empty
    end
  end
end
