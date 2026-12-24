# frozen_string_literal: true

require 'support/service_helpers'

RSpec.describe Permit::Services::AccessRequests do
  include_context 'with a stub server'

  let(:refused) do
    raise_error(ArgumentError, 'review has a role, and approving gives the role of the request. ' \
                               'Change that first with permit.elements.' \
                               'update_access_request_reviewer.')
  end

  it 'refuses to approve with another role than that of the request' do
    expect do
      permit.access_requests.approve('r', config: 'c', user: 'u', tenant: 't', role: 'admin')
    end.to refused
    expect { permit.elements.approve_access_request('c', 'r', elements_token: 'x', role: 'admin') }
      .to refused
  end
end
