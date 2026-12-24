# frozen_string_literal: true

# The calls whose reply is a decision or a list from the PDP.
module DecisionCalls
  CHECK = { user: 'jane', action: 'read', resource: 'document:report-7' }.freeze
  JANE = { type: 'user', id: 'jane' }.freeze
  REPORT = { type: 'document', id: 'report-7', tenant: 'acme' }.freeze
  QUESTION = { subject: JANE, action: 'read', resource: REPORT }.freeze
  URL = 'https://app.example.com/reports?id=7'

  # Each call by its name, with the shortest reply that it accepts.
  ALL = {
    'check' => ['{"allow":true}', ->(p) { p.check('jane', 'read', 'document') }],
    'check_url' => ['{"allow":true}', ->(p) { p.check_url('jane', 'GET', URL, tenant: 'acme') }],
    'bulk_check' => ['{"allow":[{"allow":true}]}', ->(p) { p.bulk_check([CHECK]) }],
    'filter_objects' => ['{"allow":[{"allow":true}]}',
                         ->(p) { p.filter_objects('jane', 'read', ['document:a']) }],
    'check_in_all_tenants' => ['{"allowed_tenants":[]}',
                               ->(p) { p.check_in_all_tenants('jane', 'read', 'document') }],
    'get_user_tenants' => ['[]', ->(p) { p.get_user_tenants('jane') }],
    'get_user_permissions' => ['{}', ->(p) { p.get_user_permissions('jane') }],
    'get_authorized_users' => ['{"resource":"document:*","tenant":"default","users":{}}',
                               ->(p) { p.get_authorized_users('read', 'document') }],
    'auth_zen.evaluation' => ['{"decision":true}', ->(p) { p.auth_zen.evaluation(QUESTION) }],
    'auth_zen.evaluations' => ['{"evaluations":[{"decision":true}]}',
                               ->(p) { p.auth_zen.evaluations([QUESTION]) }],
    'auth_zen.search_subjects' => ['{"results":[]}',
                                   ->(p) { p.auth_zen.search_subjects('user', 'read', REPORT) }],
    'auth_zen.search_resources' => ['{"results":[]}',
                                    ->(p) { p.auth_zen.search_resources(JANE, 'read', 'doc') }],
    'auth_zen.search_actions' => ['{"results":[]}',
                                  ->(p) { p.auth_zen.search_actions(JANE, REPORT) }]
  }.freeze
end
