# frozen_string_literal: true

# How the code of 1.0 in MIGRATION.md runs. Each change has the replies of the server, what the code
# gives, the requests that it makes, and fields of the last body.
#
# A reply is a status and a body. A text in place of the body names a shared case, and a Hash after
# it has other fields for the object, or for a second item if the reply is a page.
module MigrationPlans
  FACTS = '/v2/facts/default/dev'
  SCHEMA = '/v2/schema/default/dev'
  ALLOWED = [200, { allow: true }].freeze
  REPORT = { 'type' => 'document', 'key' => 'q3', 'tenant' => 'acme',
             'context' => { 'tenant' => 'acme' } }.freeze

  SILENT = {
    'RUBY-1-01' => { replies: [[403, {}]], gives: false, asks: ['POST /allowed'] },
    'RUBY-1-02' => { replies: [[200, { result: true }]], gives: false, asks: ['POST /allowed'] },
    'RUBY-1-03' => {
      replies: [ALLOWED], gives: true, asks: ['POST /allowed'], sends: { 'resource' => REPORT }
    },
    'RUBY-1-04' => {
      replies: [ALLOWED], gives: true, asks: ['POST /allowed'],
      sends: { 'resource' => { 'type' => 'document', 'tenant' => 'default',
                               'context' => { 'tenant' => 'default' } } }
    },
    'RUBY-1-05' => { gives: Permit::Client },
    'RUBY-1-06' => { replies: [ALLOWED], gives: true, asks: ['POST /allowed'] },
    'RUBY-1-07' => { gives: Permit::Client },
    'RUBY-1-08' => {
      replies: [[200, 'users.update/all']], gives: Permit::Models::UserRead,
      asks: ["PATCH #{FACTS}/users/alex"], sends: { 'email' => 'alex@example.com' }
    },
    'RUBY-1-09' => {
      replies: [[200, 'roles.list/all'], [200, 'roles.list/all'], [200, []]],
      gives: ['The name'],
      asks: ["GET #{SCHEMA}/roles?page=1&per_page=1", "GET #{SCHEMA}/roles?page=1&per_page=100",
             "GET #{SCHEMA}/roles?page=2&per_page=100"]
    },
    'RUBY-1-10' => {
      replies: [[200, 'roleAssignments.list/all',
                 { 'role' => 'admin', 'resource_instance' => nil }], [200, []]],
      gives: ['admin'],
      asks: [1, 2].map do |page|
        "GET #{FACTS}/role_assignments?tenant=acme&user=alex&page=#{page}&per_page=1000"
      end
    },
    'RUBY-1-11' => {
      replies: [[201, 'users.sync/all']], gives: true, asks: ["PUT #{FACTS}/users/alex"],
      sends: { 'key' => 'alex', 'email' => 'alex@example.com' }
    },
    'RUBY-1-12' => { replies: [[404, {}]], gives: nil, asks: ["DELETE #{FACTS}/users/alex"] },
    'RUBY-1-14' => {
      replies: [[200, 'elements.loginAs/all']], gives: String,
      asks: ['POST /v2/auth/elements_login_as'],
      sends: { 'user_id' => 'alex', 'tenant_id' => 'acme' }
    },
    'RUBY-1-15' => {
      replies: [[200, 'users.get/all', { 'attributes' => { 'department' => 'finance' } }]],
      gives: 'finance', asks: ["GET #{FACTS}/users/alex"]
    },
    'RUBY-1-16' => {
      replies: [[200, 'relationshipTuples.list/all'], [200, []]],
      gives: ['232d562b-0000-4000-8000-000000000001'],
      asks: [1, 2].map do |page|
        "GET #{FACTS}/relationship_tuples?subject=folder%3Areports&page=#{page}&per_page=100"
      end
    },
    'RUBY-1-17' => {
      replies: [ALLOWED], gives: true, asks: ['POST /allowed'],
      sends: { 'user' => { 'key' => 'alex',
                           'attributes' => { 'joined_at' => '2026-01-31T09:30:00Z' } } }
    }
  }.freeze

  OTHERS = {
    'RUBY-1-20' => { gives: ['permit-sdk', '~> 1.0'] },
    'RUBY-1-21' => { gives: Permit::Client },
    'RUBY-1-22' => {
      replies: [ALLOWED], gives: true, asks: ['POST /allowed'],
      sends: { 'user' => { 'key' => 'alex', 'attributes' => { 'department' => 'finance' } },
               'resource' => { **REPORT, 'attributes' => { 'classified' => true } },
               'context' => { 'ip' => '192.0.2.7' } }
    },
    'RUBY-1-23' => {
      replies: [[200, 'users.sync/all'], [200, 'tenants.get/all']],
      gives: Permit::Models::TenantRead,
      asks: ["PUT #{FACTS}/users/alex", "GET #{FACTS}/tenants/acme"]
    },
    'RUBY-1-24' => {
      replies: [[200, 'roleAssignments.assign/all'], [404, {}],
                [200, 'resourceInstances.create/all']],
      gives: Permit::Models::ResourceInstanceRead,
      asks: ["POST #{FACTS}/role_assignments", "GET #{FACTS}/resource_instances/document%3Aq3",
             "POST #{FACTS}/resource_instances"],
      sends: { 'key' => 'q3', 'resource' => 'document', 'tenant' => 'acme' }
    },
    'RUBY-1-25' => {
      replies: [[200, 'users.create/all']], gives: Permit::Models::UserRead,
      asks: ["POST #{FACTS}/users"],
      sends: { 'key' => 'alex', 'first_name' => 'Alex', 'email' => 'alex@example.com' }
    },
    'RUBY-1-26' => {
      replies: [[200, 'roles.update/all']], gives: Permit::Models::RoleRead,
      asks: ["PATCH #{SCHEMA}/roles/editor"], sends: { 'extends' => ['viewer'] }
    }
  }.freeze

  ALL = { **SILENT, **OTHERS }.freeze
end
