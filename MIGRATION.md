# Upgrade the Ruby SDK

Version 1.0.0 of the gem `permit-sdk` has a new public API. This guide is for code that was written
before it. Each change has an ID that stays the same, such as `RUBY-1-01`.

| Your application uses | Read |
| --- | --- |
| The gem `permit-sdk` 0.0.4 from RubyGems | Everything up to [RUBY-1-23](#ruby-1-23--calls-of-the-client), and [RUBY-1-27](#ruby-1-27--tests-of-your-application) |
| The commit `cadcc45` of this repository, through a `git:` line in the Gemfile | The same. If you also use `OpenapiClient`, read everything. |
| A client with the module `OpenapiClient` that you generated from the API description of Permit | Everything |

An agent can apply this guide with the [migration skill][skill].

## Before you start

1. Run the application on Ruby 3.3 or later.
2. Make sure that a test covers each call to Permit: what it sends, what your code does with the
   result, and what happens if the call fails. Ruby reports a wrong name only when the line runs.
3. Read [the changes that Ruby does not report](#changes-that-ruby-does-not-report) first. Search
   your code for each of them.
4. Change the gem and all calls to it in one step. An application can't have both versions, because
   both use the name `Permit`.

A client that you generated yourself can stay in the application, because 1.0 does not use the name
`OpenapiClient`. So you can move its calls one at a time.

The samples show the old code under "Before:" and the new code under "1.0:". The old samples use
these names:

| Name | Stands for |
| --- | --- |
| `permit` | `Permit.new(api_key, pdp_url)` |
| `client` | `permit.api.client`, or the `OpenapiClient::ApiClient` of a client that you generated |
| `users`, `roles` and others | `OpenapiClient::UsersApi.new(client)`, `OpenapiClient::RolesApi.new(client)` and so on |
| `project`, `environment` | The keys or IDs that each call takes first |

In the new samples, `permit` is the client of [RUBY-1-21](#ruby-1-21--create-the-client).

## Changes that Ruby does not report

These calls still run, or only fail when something else goes wrong. Check each of them.

### RUBY-1-01 · A rescue with an old error class never runs

In 1.0 each failed call raises a `Permit::Error`. A `rescue` that names an old class does not catch
it, so the error goes on to the code that called yours.

Before:

```ruby
begin
  allowed = permit.check('alex', 'read', 'document')
rescue RuntimeError, SystemCallError, JSON::ParserError => e
  reason = e.message
  allowed = false
end
```

1.0:

```ruby
begin
  allowed = permit.check('alex', 'read', 'document')
rescue Permit::Error => e
  reason = e.message
  allowed = false
end
```

| Before | 1.0 |
| --- | --- |
| `RuntimeError` from `check` | `Permit::ApiError`, or its subclass for the status |
| `Errno::ECONNREFUSED`, `SocketError` and other errors of the network | `Permit::ConnectionError` |
| `Net::OpenTimeout`, `Net::ReadTimeout` | `Permit::TimeoutError`, which is a `Permit::ConnectionError` |
| `JSON::ParserError` | `Permit::UnexpectedResponseError` |
| `OpenapiClient::ApiError` for an error reply | `Permit::ApiError`, or its subclass for the status |
| `OpenapiClient::ApiError` for a call without a reply | `Permit::ConnectionError` |
| `KeyError` from `sync_user` | `ArgumentError` |
| `e.code`, the status | `e.status` |
| `e.response_body` | `e.code`, `e.detail`, `e.request_id` and `e.additional_info`. The raw body is not available. |
| `e.response_headers` | `e.request_id`, and `e.retry_after` of a `Permit::RateLimitedError` |

**`e.code` has another meaning.** In 1.0 it is the error code of the API, such as `NOT_FOUND`. So
`e.code == 404` is never true. Use the class or `e.status`.

The subclasses of `Permit::ApiError` are `Permit::UnauthorizedError` (401), `Permit::ForbiddenError`
(403), `Permit::NotFoundError` (404), `Permit::ConflictError` (409), `Permit::ValidationError`
(422), `Permit::RateLimitedError` (429) and `Permit::ServerError` (500 to 599).

An argument that is not valid raises an `ArgumentError`, before anything is sent. It is a mistake in
the program and no `Permit::Error`. A `rescue StandardError` around a check catches it too, so the
mistake then looks like a failure of the PDP.

### RUBY-1-02 · A reply of the PDP in another form raises

In 1.0 `check` returns `true` or `false` only if the reply has that value in its field `allow`. All
other replies raise a `Permit::UnexpectedResponseError`: an empty object, a decision under another
name, or the HTML page of a proxy. Code that got `false` for such a reply now gets the error.

Before:

```ruby
allowed = permit.check('alex', 'read', 'document')
```

1.0:

```ruby
begin
  allowed = permit.check('alex', 'read', 'document')
rescue Permit::UnexpectedResponseError
  allowed = false
end
```

A fake PDP in a test has to answer with `{"allow": true}` or `{"allow": false}`.
[Decisions](docs/decisions.md) lists the replies that the client accepts.

### RUBY-1-03 · A resource without a tenant is in the default tenant

In 1.0 the client sends the tenant `default` for a resource that names none, also if the resource is
a Hash. It also puts the tenant into the context of the resource, where your own policy code can
read it as `input.resource.context.tenant`.

Name the tenant of each resource. If your application has several tenants, create the client with
`default_tenant: nil`. A check without a tenant then raises an `ArgumentError`, so you find the
calls that name none.

Before:

```ruby
permit.check('alex', 'read', { type: 'document', key: 'q3' })
```

1.0:

```ruby
permit = Permit::Client.new(default_tenant: nil)
permit.check('alex', 'read', { type: 'document', key: 'q3', tenant: 'acme' })
```

A text such as `'document:q3'` names no tenant. With `default_tenant: nil`, write a Hash in its
place.

### RUBY-1-04 · A resource type without an object sends no key

In 1.0 the text `'document'` asks about the type, and the request has no `key`. The PDP then does
not look at a single object. If your data has an object whose key is the same as the type, name it
with `'document:document'`.

Before:

```ruby
permit.check('alex', 'read', 'document')
# "resource": {"type": "document", "key": "document", "tenant": "default"}
```

1.0:

```ruby
permit.check('alex', 'read', 'document')
# "resource": {"type": "document", "tenant": "default", "context": {"tenant": "default"}}
```

The first colon ends the type, so `'document:a:b'` is the object `a:b`. A text that ends with the
colon, such as `'document:'`, raises an `ArgumentError`. Your code can make it from an empty ID.

### RUBY-1-05 · The client reads three environment variables

| Variable | Used if this argument is not given |
| --- | --- |
| `PERMIT_API_KEY` | `api_key:` |
| `PERMIT_PDP_URL` | `pdp_url:` |
| `PERMIT_API_URL` | `api_url:` |

Check that these variables hold the right values where the application runs. An empty variable
counts as not set. Without a variable and an argument, the PDP is at `http://localhost:7766` and the
API at `https://api.permit.io`.

Before:

```ruby
permit = Permit.new(ENV['PERMIT_API_KEY'], ENV['PDP_URL'])
```

1.0:

```ruby
permit = Permit::Client.new(pdp_url: ENV.fetch('PDP_URL'))
```

An argument that is `nil` or blank raises an `ArgumentError`. So use `fetch`, or leave the argument
out.

### RUBY-1-06 · One time limit for a call, and repeats

In 1.0 each call has one limit of 30 seconds, for connecting, every attempt, the waits between them
and reading the reply. Before a call raises, the client sends the request again up to 3 times:

- After status 429, for every request except `api_keys.rotate_secret`.
- After status 500, 502, 503 or 504 or a lost connection, only if sending twice is safe. That
  includes reads, deletes and checks, `users.sync` and assigning a role. It excludes most calls that
  create or update something.
- Never when the time is over.

If the PDP is down, a check takes longer to raise than one attempt does. Where a user waits for the
answer, set a short `pdp_timeout`. If your own code or a job repeats a failed call, set
`max_retries: 0` or take your repeats out.

Before:

```ruby
permit = Permit.new(api_key, pdp_url)
permit.api.client.config.timeout = 10
```

1.0:

```ruby
permit = Permit::Client.new(api_timeout: 10, pdp_timeout: 3, max_retries: 1, max_backoff: 0.5)
allowed = permit.with_timeout(1).check('alex', 'read', 'document')
```

`with_timeout` returns a client with another limit, on the same connections. See
[Sending a request again](docs/http-client.md#sending-a-request-again) for the complete rules.

### RUBY-1-07 · Nothing is logged unless you give a logger

In 1.0 the client writes nothing by itself, and there is no debug switch. With the option `logger`,
it writes one line for each request at the level `debug`, and warnings about the settings. The lines
have no keys, no headers and no bodies.

Before:

```ruby
permit = Permit.new(api_key, pdp_url, 'https://api.permit.io', true, logger)
client.config.debugging = true
```

1.0:

```ruby
permit = Permit::Client.new(logger: logger)
```

The logger is any object with the methods `debug?`, `debug` and `warn`, such as `Rails.logger` or a
`Logger`. To see the requests, set its level to `debug`.

### RUBY-1-08 · nil clears a field, is left out, or raises

| In 1.0 | Does |
| --- | --- |
| `permit.users.update('alex', email: nil)` | Clears the email. The same goes for each field of an update that can be empty. |
| `permit.users.sync(key: 'alex', email: nil)` | Leaves the email out, as `create` does |
| `permit.roles.update('editor', name: nil)` | Raises an `ArgumentError`, because a role needs a name |
| `permit.role_assignments.list(tenant: nil)`, an empty Array and a blank text | Raises an `ArgumentError`. This is so for each filter of a list. Only `role` in `users.list` and `tenants.list_tenant_users` can be an empty text, which finds the users without a role. |
| `nil` or a blank text as the tenant or the resource instance of a role assignment | Raises an `ArgumentError`. Leave out the field that does not apply. |

So a variable that is `nil` when there is nothing to change now clears the stored value. Take it out
of the Hash with `compact`, or pass `Permit::UNSET`.

Before:

```ruby
changes = OpenapiClient::UserUpdate.new(email: email, first_name: first_name)
users.update_user(project, environment, 'alex', changes)
```

1.0:

```ruby
changes = { email: email, first_name: first_name }.compact
permit.users.update('alex', changes)
```

If the value of a filter is missing, decide what that means. A list without the filter has the items
of all tenants or users. If the user may see none, do not make the call.

### RUBY-1-09 · A list returns one page

In 1.0 `list` returns a `Permit::Page` in place of an Array. It has 30 items if you don't say
`per_page`. To read every item, use `all`, which asks for the next page when the loop gets there.

A `Page` has `empty?` and the methods of `Enumerable`, such as `map`, `first`, `count` and `any?`.
`blank?` and `present?` of Rails work too. But a page is an object, so an `if` alone takes it for
true also when it has no items, and it is never equal to an Array. Use `empty?`, or take the Array
from `items`.

Before:

```ruby
found = roles.list_roles(project, environment, per_page: 100)
has_roles = found != []
names = found.map(&:name)
```

1.0:

```ruby
has_roles = permit.roles.list(per_page: 1).any?
names = permit.roles.all.map(&:name)
```

| Before | 1.0 |
| --- | --- |
| `found.data` of a `PaginatedResultUserRead` and others | `found.items`, or a loop over the page |
| `found.total_count`, `found.page_count` | The same names. They are `nil` for a list whose reply has no counts. |
| `found.size`, `found[0]` | `found.count`, `found.first` |
| A loop that counts up `page:` | A loop over `all`. Each page is a call that can raise. |

`all` reads until a page is empty, so it sends one request more than there are pages. A fake server
in a test has to answer the page after the last one with an empty list.

### RUBY-1-10 · Lists of role assignments include those on resource instances

In 1.0 `role_assignments.list` has the roles in a tenant and those on single objects of the tenant.
`resource_instance` names the object, such as `document:q3`, and is `nil` for a role in the whole
tenant. Check it before you take an assignment for a role in the tenant.

Before:

```ruby
found = assignments.list_role_assignments(project, environment, user: 'alex', tenant: 'acme')
roles_in_tenant = found.map(&:role)
```

1.0:

```ruby
found = permit.role_assignments.all(user: 'alex', tenant: 'acme')
roles_in_tenant = found.reject(&:resource_instance).map(&:role)
```

### RUBY-1-11 · A sync is one request and tells whether the user is new

In 1.0 `users.sync` sends one `PUT`, and returns a `Permit::UserSyncResult`. It has the `user` and
`created?`. Fields that you leave out stay as they are, and new attributes replace all old ones. A
sync with only a `key` is fine too.

Before:

```ruby
user = permit.sync_user({ key: 'alex', email: 'alex@example.com' })
id = user.id
```

1.0:

```ruby
result = permit.users.sync(key: 'alex', email: 'alex@example.com')
id = result.user.id
is_new = result.created?
```

After a lost reply the client sends the request again, and `created?` can then be false for a new
user. So don't use it alone to decide whether to give a role. `users.sync` takes roles in
`role_assignments:`, and adds those that the user does not have.

### RUBY-1-12 · A repeated delete succeeds when the object is gone

If a request to delete one object ends without a clear answer, the client sends it again, see
[RUBY-1-06](#ruby-1-06--one-time-limit-for-a-call-and-repeats). If the next attempt finds no such
object, the call succeeds, because the first one can have deleted it. It also succeeds then if the
key was wrong, because the client can't tell the difference.

Without such an earlier attempt, a delete of an object that does not exist raises a
`Permit::NotFoundError`. A removal that names several things, such as `users.unassign_role` and
`role_assignments.unassign`, raises it in both cases.

Before:

```ruby
begin
  users.delete_user(project, environment, 'alex')
rescue OpenapiClient::ApiError => e
  raise unless e.code == 404
end
```

1.0:

```ruby
begin
  permit.users.delete('alex')
rescue Permit::NotFoundError
  # The user is gone already.
end
```

### RUBY-1-13 · Proxies and redirects

In 1.0 the client uses the proxy in the environment variable `https_proxy` or `HTTPS_PROXY`, and
only for an `https` URL. The hosts in `no_proxy` and this machine are always reached directly. An
`http` URL never uses a proxy, so give the PDP behind a proxy an `https` URL. The client has no
setting for a proxy. See [Proxies](docs/http-client.md#proxies).

Before:

```sh
export http_proxy=http://proxy.example.com:8080
```

1.0:

```sh
export https_proxy=http://proxy.example.com:8080
```

The client does not follow a redirect. It raises a `Permit::UnexpectedResponseError`. Use the final
address as the URL of the PDP and of the API.

### RUBY-1-14 · Models and credentials print without their values

In 1.0 `to_s` and `inspect` of a model are for logs. They show `[REDACTED]` in place of names, email
addresses, attributes and credentials. The methods of the model have the values, and `to_h` has all
of them as a Hash. JSON of a model has them too, with the names of the API. Only a credential is
`[REDACTED]` there.

A credential, such as the URL of a login or the secret of a new API key, is a `Permit::Secret`. Read
it with `reveal`. Without that, Ruby puts the text `[REDACTED]` into a redirect or a file, and
reports nothing.

Before:

```ruby
session = permit.elements.login_as('alex', 'acme')
url = session.redirect_url
```

1.0:

```ruby
session = permit.elements.login_as(user: 'alex', tenant: 'acme')
url = session.redirect_url.reveal
```

| Before | 1.0 |
| --- | --- |
| `user.to_hash` | `user.to_h`, with Symbols as the names of the fields |
| `JSON.generate(user.to_hash)` | `JSON.generate(user)` |
| `render json: user` in Rails | The same. A credential, such as that of `render json: session`, needs `reveal`. |
| `render json: user, only: [:key]` in Rails, or `except:` | `render json: user.as_json.slice('key')`. A model does not use these options. |
| `session.redirect_url`, `session.token` | `session.redirect_url.reveal`, `session.token.reveal` |
| `api_key.secret` | `api_key.secret.reveal` |

`==` compares the values of two models. In 1.0 a field that was not given is not equal to `nil`.

### RUBY-1-15 · Names inside attributes are texts

In 1.0 the names inside the attributes of a reply are Strings at every depth, as in the JSON of the
API. A Symbol finds nothing, and `[]` then returns `nil`.

Before:

```ruby
department = users.get_user(project, environment, 'alex').attributes[:department]
```

1.0:

```ruby
department = permit.users.get('alex').attributes['department']
```

This is so for all free-form data, such as `context` and `input` of an audit log. What you send can
have Strings or Symbols as names. The Hash of a reply is frozen, so change a copy.

### RUBY-1-16 · object_id of a relationship tuple is not the ID of the object

This concerns a client that you generated. In 1.0 the ID of the object of a relationship tuple is
`object_uuid`. The old line with `object_id` still runs, because every object in Ruby has this
method, and returns a number that has nothing to do with Permit.

Before:

```ruby
tuples = OpenapiClient::RelationshipTuplesApi.new(client)
found = tuples.list_relationship_tuples(project, environment, subject: 'folder:reports')
ids = found.map(&:object_id)
```

1.0:

```ruby
found = permit.relationship_tuples.all(subject: 'folder:reports')
ids = found.map(&:object_uuid)
```

The key of the object, such as `document:q3`, is `object_key` in 1.0. Ruby reports the old name
`object`, because a tuple has no such method.

### RUBY-1-17 · Attributes and context take only the types of JSON

In 1.0 a value in the attributes, or in the context of a check, is a text, a number, `true`,
`false`, `nil`, an Array or a Hash. Any other object, such as a `Time`, raises an `ArgumentError`,
and nothing is sent. That can depend on the data: a user whose `deleted_at` is `nil` passes, and the
first one with a time raises. So look at each call that passes the values of a database record.

Before:

```ruby
user = { key: 'alex', attributes: { joined_at: Time.utc(2026, 1, 31, 9, 30) } }
allowed = permit.check(user, 'read', 'document:q3')
```

1.0:

```ruby
user = { key: 'alex', attributes: { joined_at: Time.utc(2026, 1, 31, 9, 30).iso8601 } }
allowed = permit.check(user, 'read', 'document:q3')
```

| Before | 1.0 |
| --- | --- |
| A `Time` or a `Date` | `time.iso8601` |
| A `BigDecimal` | `price.to_f` for a number, or `price.to_s` for a text |
| An Integer that does not fit into 64 bits, in an object that you create or change | `number.to_s` |

If a policy compares such a value, give it the form that the policy expects.

## Setup

### RUBY-1-20 · Install

1.0 needs Ruby 3.3 or later. The gem comes from RubyGems and needs one other gem, `json`.

Before:

```ruby
gem 'permit-sdk', git: 'https://github.com/permitio/permit-ruby.git',
                  ref: 'cadcc45672ac6178f0873b44b500397de0569118'
```

1.0:

```ruby
gem 'permit-sdk', '~> 1.0'
```

1. Change the line in the Gemfile, and run `bundle install`. A line with `~> 0.0.4` or with a Git
   reference stays on the old version until you change it. A line without a version takes 1.0 with
   the next `bundle update`.
2. Delete `gem 'typhoeus'` if nothing else in the application uses it. 1.0 sends its requests with
   `Net::HTTP`.
3. Bundler builds `json` when it installs it, so the machine that installs needs a C compiler and
   the header files of Ruby. Small images, such as those with Alpine Linux, can lack them.
4. If your own code uses the class `Logger` on Ruby 4.0 or later, add `gem 'logger'`. 1.0 does not
   bring it.

Both `require 'permit-sdk'` and `require 'permit'` load the SDK. Bundler loads it by itself in
Rails.

### RUBY-1-21 · Create the client

In 1.0 `Permit` is a module, and `Permit::Client` is the client for the PDP and for the Permit API.
It takes its settings as keywords.

Before:

```ruby
permit = Permit.new(ENV.fetch('PERMIT_API_KEY'), 'http://pdp:7766')
```

1.0:

```ruby
permit = Permit::Client.new(
  api_key: ENV.fetch('PERMIT_API_KEY'),
  pdp_url: 'http://pdp:7766'
)
```

Create one client when the application starts, such as in `config/initializers/permit.rb`, and use
it everywhere. Threads can share it, and it works after a `fork`.

| Before | 1.0 |
| --- | --- |
| `Permit.new(token, pdp_url, api_url, debug, logger)` | `Permit::Client.new(api_key: token, pdp_url: pdp_url, api_url: api_url, logger: logger)` |
| `Permit::DEFAULT_PDP_URL`, `Permit::DEFAULT_API_URL` | None. Leave the argument out. |
| `Permit::DEFAULT_TENANT` | The option `default_tenant` |
| `permit.config.context.project_id`, `permit.config.context.environment_id` | `permit.get_scope.project`, `permit.get_scope.environment` |
| `permit.api`, `permit.elements` | The services, such as `permit.users` and `permit.elements`. See [RUBY-1-23](#ruby-1-23--calls-of-the-client). |
| `permit.api.client`, `OpenapiClient.configure`, `OpenapiClient::Configuration` | None. The options of the client are the only settings. |
| `PermitConfig`, `PermitApiClient`, `UsersApi` and other names outside of `Permit` | None |

## Calls and models

### RUBY-1-22 · Permission checks

In 1.0 the context is a keyword.

Before:

```ruby
user = { key: 'alex', attributes: { department: 'finance' } }
report = { type: 'document', key: 'q3', tenant: 'acme', attributes: { classified: true } }
allowed = permit.check(user, 'read', report, { ip: '192.0.2.7' })
```

1.0:

```ruby
user = { key: 'alex', attributes: { department: 'finance' } }
report = { type: 'document', key: 'q3', tenant: 'acme', attributes: { classified: true } }
allowed = permit.check(user, 'read', report, context: { ip: '192.0.2.7' })
```

These arguments raise an `ArgumentError`, and nothing is sent:

| Argument | What to do |
| --- | --- |
| A fourth argument without `context:` | Name it |
| A Hash for the resource without braces | Put braces around it. Ruby takes it for keywords. |
| `nil` or a blank text as a user, an action, a type, a key or a tenant | Check values that come from a request before you use them |
| `key: nil` for an object that is not stored yet | Leave `key` out, to ask about the type |
| An Integer as a key, such as the ID of a record | Use `user.id.to_s` |
| A `Time` or another object that is no JSON, in the attributes or the context | See [RUBY-1-17](#ruby-1-17--attributes-and-context-take-only-the-types-of-json) |
| A name that is no field, such as `id` in place of `key`, or `tenants` | A user has `key`, `email`, `first_name`, `last_name` and `attributes`. A resource has `type`, `key`, `tenant`, `attributes` and `context`. |

A client that you generated from the description of the PDP has these calls:

| Before | 1.0 |
| --- | --- |
| `is_allowed_allowed_post` | `permit.check(user, action, resource)` |
| `is_allowed_bulk_allowed_bulk_post` | `permit.bulk_check(checks)`. It returns an Array of `true` and `false`. |
| `is_allowed_all_tenants_allowed_all_tenants_post` | `permit.check_in_all_tenants(user, action, resource)`. It returns the tenants that allow the action. |
| `is_allowed_url_allowed_url_post` | `permit.check_url(user, http_method, url, tenant: tenant)` |
| `get_user_permissions_user_permissions_post` | `permit.get_user_permissions(user, tenants: tenants)`. It returns a Hash by object, such as `__tenant:acme`. |
| `get_user_tenants_user_tenants_post` | `permit.get_user_tenants(user)` |
| `authorized_users_authorized_users_post` | `permit.get_authorized_users(action, resource)` |
| `list_role_assignments_local_role_assignments_get` | `permit.get_local_role_assignments(user: user)` |

`permit.filter_objects` is new. It returns the objects of a list that a user may act on, with one
request. See [Decisions](docs/decisions.md).

### RUBY-1-23 · Calls of the client

| Before | 1.0 |
| --- | --- |
| `permit.check(user, action, resource, context)` | `permit.check(user, action, resource, context: context)`, see [RUBY-1-22](#ruby-1-22--permission-checks) |
| `permit.sync_user(user)`, `permit.api.users.sync_user(user)` | `permit.users.sync(user)`, see [RUBY-1-11](#ruby-1-11--a-sync-is-one-request-and-tells-whether-the-user-is-new) |
| `permit.api.users.get(key)` | `permit.users.get(key)` |
| `permit.api.tenants.get(key)` | `permit.tenants.get(key)` |
| `permit.api.resources.get(key)` | `permit.resources.get(key)` |
| `permit.elements.login_as(user_id, tenant_id)` | `permit.elements.login_as(user: user_id, tenant: tenant_id)`, see [RUBY-1-14](#ruby-1-14--models-and-credentials-print-without-their-values) |

Before:

```ruby
permit.sync_user({ key: 'alex', email: 'alex@example.com' })
tenant = permit.api.tenants.get('acme')
```

1.0:

```ruby
permit.users.sync(key: 'alex', email: 'alex@example.com')
tenant = permit.tenants.get('acme')
```

A method that takes an object takes a Hash, the same fields as keywords, or a model, see
[RUBY-1-25](#ruby-1-25--models).

In 1.0 a key is a text in every call. An Integer, such as the ID of a record, raises an
`ArgumentError`, and nothing is sent. So write `user.id.to_s`.

A call that names one object by its key, such as `permit.users.get` and `permit.users.delete`, puts
the key into the URL. It also raises an `ArgumentError` for a key that is blank, that has a slash or
a control character, or that is only one or two dots. With the setting `facts_via_pdp: true`, the
calls that go through the PDP also refuse a key that holds a backslash, `?`, `#` or an escape such as
`%20`, or that ends with `;`. For an object with such a key, pass its ID. A list returns it.

### RUBY-1-24 · Calls of OpenapiClient

In 1.0 each class of `OpenapiClient` is a service of the client, and no call takes the project and
the environment first. The client looks them up with the API key. For another environment, use
`permit.with_scope('my-project', 'staging')`.

Before:

```ruby
assignments = OpenapiClient::RoleAssignmentsApi.new(client)
editor = OpenapiClient::RoleAssignmentCreate.new(user: 'alex', role: 'editor', tenant: 'acme')
assignments.assign_role(project, environment, editor)

instances = OpenapiClient::ResourceInstancesApi.new(client)
begin
  instances.get_resource_instance(project, environment, 'document:q3')
rescue OpenapiClient::ApiError => e
  raise unless e.code == 404

  q3 = OpenapiClient::ResourceInstanceCreate.new(key: 'q3', resource: 'document', tenant: 'acme')
  instances.create_resource_instance(project, environment, q3)
end
```

1.0:

```ruby
permit.role_assignments.assign(user: 'alex', role: 'editor', tenant: 'acme')

begin
  permit.resource_instances.get('document:q3')
rescue Permit::NotFoundError
  permit.resource_instances.create(key: 'q3', resource: 'document', tenant: 'acme')
end
```

The name of a method is the old name without the object behind the verb: `create_user` is
`users.create`, and `list_users` is `users.list` for one page and `users.all` for all of them. The
last column has the methods with another name.

| Before | 1.0 | Other names |
| --- | --- | --- |
| `APIKeysApi` | `api_keys` | `get_environment_api_key` is `get_environment_key`, `rotate_api_key` is `rotate_secret`, `get_api_key_scope` is `permit.get_scope` |
| `AuditLogsApi` | `audit_logs` | `get_detailed_audit_log` is `get` |
| `AuthenticationApi` | `elements` | `elements_login_as` is `login_as` |
| `ConditionSetRulesApi` | `condition_set_rules` | `assign_set_permissions` is `create`, `unassign_set_permissions` is `delete`, `list_set_permissions` is `list` |
| `ConditionSetsApi` | `condition_sets` | `get_condition_set_ancestors` is `ancestors`, `get_condition_set_descendants` is `descendants` |
| `ElementsConfigsApi` | `elements_configs` | |
| `EnvironmentsApi` | `environments` | `copy_environment_async` is `start_copy`, `get_copy_environment_async_result` is `get_copy_result` |
| `PolicyDecisionPointsApi` | `pdps` | `list_pdp_configs` is `list`, `refresh_environment_pdp_data` is `refresh`, `refresh_pdp_data` is `refresh_pdp` |
| `ProjectsApi` | `projects` | |
| `ResourceActionsApi` | `resource_actions` | |
| `ResourceAttributesApi` | `resource_attributes` | |
| `ResourceInstancesApi` | `resource_instances` | |
| `ResourceRolesApi` | `resource_roles` | `assign_permissions_to_resource_role` is `assign_permissions`, `remove_permissions_from_resource_role` is `remove_permissions`, `get_resource_role_ancestors` is `ancestors`, `get_resource_role_descendants` is `descendants` |
| `ResourcesApi` | `resources` | |
| `RoleAssignmentsApi` | `role_assignments` | `assign_role` is `assign`, `unassign_role` is `unassign`, `bulk_assign_role` is `bulk_assign`, `bulk_unassign_role` is `bulk_unassign` |
| `RolesApi` | `roles` | `assign_permissions_to_role` is `assign_permissions`, `remove_permissions_from_role` is `remove_permissions`, `get_role_ancestors` is `ancestors`, `get_role_descendants` is `descendants` |
| `TenantsApi` | `tenants` | `add_user_to_tenant` is `add_user`, `delete_tenant_user` is `remove_user`, `list_tenant_users` is `list_tenant_users` |
| `UserAttributesApi` | `user_attributes` | |
| `UsersApi` | `users` | `replace_user` is `sync`, `assign_role_to_user` is `assign_role`, `unassign_role_from_user` is `unassign_role` |

Calls that are not here are in [RUBY-1-26](#ruby-1-26--calls-without-a-replacement).

A client that you generated later also has these classes. OpenAPI Generator makes their names from
the groups of the API description, so if yours differ, look for the name of the method.

| Before | 1.0 | Other names |
| --- | --- | --- |
| `AccessRequestsEAPApi` | `access_requests` | A name with `_v2_elements_` is the call of `elements` with the part before it, such as `elements.approve_access_request` |
| `BulkOperationsApi` | `users`, `tenants`, `roles` and `resource_instances` | `bulk_create_users` is `users.bulk_create`, `bulk_replace_users` is `users.bulk_replace`, `bulk_delete_users` is `users.bulk_delete`, `bulk_create_tenants` is `tenants.bulk_create`, `bulk_delete_tenants` is `tenants.bulk_delete`, `bulk_create_or_replace_roles` is `roles.bulk_replace`, `bulk_replace_resource_instances` is `resource_instances.bulk_replace`, `bulk_delete_resource_instances` is `resource_instances.bulk_delete` |
| `ElementsConfigsEAPApi` | `elements_configs` | |
| `GroupsApi` | `groups` | `get_direct_group` is `get`, `list_direct_group` is `list`, `assign_group_to_group` is `join_group`, `remove_group_from_group` is `leave_group` |
| `ImplicitGrantsApi` | `resource_roles` | `create_implicit_grant` is `create_role_derivation`, `delete_implicit_grant` is `delete_role_derivation`, `update_implicit_grants_conditions` is `update_role_derivation_conditions` |
| `OperationApprovalEAPApi` | `elements` | |
| `PolicyGuardsEAPApi` | `policy_guards` | `associate_policy_guard_scope` is `associate_project`, `disassociate_policy_guard_scope` is `disassociate_project` |
| `ProxyConfigApi` | `proxy_configs` | |
| `RelationshipTuplesApi` | `relationship_tuples` | |
| `ResourceActionGroupsApi` | `resource_action_groups` | |
| `ResourceRelationsApi` | `resource_relations` | |
| `UserInvitesApi` | `user_invites` | |

These arguments and results are not the same as before:

| Before | 1.0 |
| --- | --- |
| The arguments `proj_id` and `env_id` | None. In `environments` the first argument is the project and the second one the environment, such as `permit.environments.get('my-project', 'staging')`. |
| `delete_elements_config(id, proj_id, env_id)` and `update_elements_config`, which have the ID first | `permit.elements_configs.delete(id)` and `permit.elements_configs.update(id, update)` |
| `list_tenant_users(proj_id, tenant_id, env_id)` | `permit.tenants.list_tenant_users(tenant)`, or `permit.tenants.all_tenant_users(tenant)` |
| `replace_user(proj_id, env_id, 'alex', user)` | `permit.users.sync(user)`, which takes the key from the user |
| `unassign_role_from_user(...)` returns the user | `permit.users.unassign_role(user, role: role, tenant: tenant)` returns `nil` |
| `AddRolePermissions`, `RemoveRolePermissions` | An Array of texts, such as `permit.roles.assign_permissions('editor', ['document:read'])` |
| `elements_login_as` with a `UserLoginRequestInput` | `permit.elements.login_as(user: user, tenant: tenant)` |
| `create_user_with_http_info(...)` and all others with this end | `permit.users.create(user)`. The status and the ID of a failed request are `e.status` and `e.request_id`. |
| `timestamp_from: 1767225600` of `list_audit_logs` | `permit.audit_logs.list(timestamp_from: Time.at(1_767_225_600))`, and the same for `timestamp_to:` |
| `detailed: true` of `list_role_assignments`, `list_relationship_tuples` or `list_resource_instances` | `permit.role_assignments.list_detailed`, `permit.relationship_tuples.list_detailed` or `permit.resource_instances.list_detailed`, or `all_detailed` for all pages |
| `include_total_count: true` of `list_relationship_tuples` or `list_resource_instances` | None. The page of `list_detailed` has the count. |
| `proj_id: id` of `list_api_keys` | `permit.api_keys.list(project: id)` |
| `missing_user_policy: 'create'` of `bulk_assign_role` | `permit.role_assignments.bulk_assign(assignments, missing_users: 'create')` |

The other filters of a list keep their names, such as `search:`, `user:` and `tenant:`. In 1.0 the
filters `user:`, `role:` and `tenant:` of `role_assignments.list` also take an Array.

Many small calls can become one:

- `role_assignments.bulk_assign`, `role_assignments.bulk_unassign` and
  `relationship_tuples.bulk_create` take a list.
- `role_assignments.assign` with a `resource_instance:` and a `tenant:` creates the instance if it
  does not exist.
- `resource_instances.bulk_replace` creates each instance that does not exist, and replaces the
  attributes of each one that does.

### RUBY-1-25 · Models

In 1.0 the models are in `Permit::Models`. A method also takes a Hash or keywords in place of a
model, so most code does not need the classes. A model can't change after it is made.

Before:

```ruby
new_user = OpenapiClient::UserCreate.new(key: 'alex', first_name: 'Alex')
new_user.email = 'alex@example.com'
user = users.create_user(project, environment, new_user)
```

1.0:

```ruby
new_user = Permit::Models::UserCreate.new(key: 'alex', first_name: 'Alex')
new_user = new_user.with(email: 'alex@example.com')
user = permit.users.create(new_user)
```

- A name that is no field raises an `ArgumentError`, also in a Hash.
- A required value that is missing raises an `ArgumentError` when you make the model. There is no
  `valid?`.
- A time is a `Time` in UTC.
- The constants of an enum keep their names, such as `Permit::Models::AttributeType::NUMBER`. Their
  values are texts.

These classes have another name:

| Before | 1.0 |
| --- | --- |
| `APIKeyCreate`, `APIKeyRead`, `APIKeyOwnerType` | `Permit::Models::ApiKeyCreate`, `Permit::Models::ApiKeyRead`, `Permit::Models::ApiKeyOwnerType` |
| `APIKeyScopeRead` with `project_id` and `environment_id` | `Permit::Scope` with `project` and `environment` |
| `AuditLog`, `DetailedAuditLog` | `Permit::Models::AuditLogRead`, `Permit::Models::AuditLogDetailedRead` |
| `EmbeddedLoginRequestOutput` | `Permit::Models::ElementsLogin` |
| `EnvironmentStats`, `Statistics` | `Permit::Models::EnvironmentWithStatistics`, `Permit::Models::EnvironmentStatistics` |
| `MemberAccessObj` | `Permit::Models::ApiKeyObjectType` |
| `PDPConfigRead` | `Permit::Models::PdpConfigRead` |
| `WebhookCreate` | `Permit::Models::WebhookCreateWithElements` |
| `PaginatedResultUserRead` and the others with this start | `Permit::Page` |

A client that you generated later can also have these:

| Before | 1.0 |
| --- | --- |
| `AccessRequestList`, `OperationApprovalList` | `Permit::Models::AccessRequestListItem`, `Permit::Models::OperationApprovalListItem` |
| `AccessRequestApproved`, `AccessRequestCanceled`, `AccessRequestDenied` | `Permit::Models::AccessRequestRead` for all of them |
| `OperationApprovalApproved`, `OperationApprovalCanceled`, `OperationApprovalDenied` | `Permit::Models::OperationApprovalRead` for all of them |
| `AuditLogModel`, `DetailedAuditLogModel`, `AuditLogObjectsModel` | `Permit::Models::AuditLogRead`, `Permit::Models::AuditLogDetailedRead`, `Permit::Models::AuditLogObjects` |
| `ActionObj`, `ResourceTypeObj`, `ResourceAttributes`, `TenantObj`, `UserObj` of an audit log | `Permit::Models::AuditLogAction`, `Permit::Models::AuditLogResource`, `Permit::Models::AuditLogResourceAttribute`, `Permit::Models::AuditLogTenant`, `Permit::Models::AuditLogUser` |
| `BulkRoleUnAssignmentReport` | `Permit::Models::BulkRoleUnassignmentReport` |
| `ConditionSet` of a policy guard | `Permit::Models::PolicyGuardConditionSet` |
| `DerivationSettings`, at the end of a longer name | `Permit::Models::RoleDerivationSettings` |
| `ElementsUserInviteCreate`, `ElementsUserInviteUpdate`, `ElementsUserInviteApprove`, `ElementsUserInviteRead` | `Permit::Models::UserInviteCreate`, `Permit::Models::UserInviteUpdate`, `Permit::Models::UserInviteApprove`, `Permit::Models::UserInviteRead` |
| `EnvironmentReadWithEmailConfig` | `Permit::Models::EnvironmentRead` |
| `ErrorCode` | `Permit::Models::ApiErrorCode` |
| `GroupRead` | `Permit::Models::GroupWithMembers` |
| `GroupReadSchema`, `GroupRoleReadSchema`, `GroupRoleResourceReadOnly`, `GroupUserReadSchema` | `Permit::Models::GroupRead`, `Permit::Models::GroupRoleRead`, `Permit::Models::GroupRoleResource`, `Permit::Models::GroupUserRead` |
| `JwksObj` | `Permit::Models::Jwks` |
| `Methods` of a proxy configuration | `Permit::Models::MappingRuleHttpMethod` |
| `PDPDataRefreshRequest`, `PDPDataRefreshResponse` | `Permit::Models::PdpDataRefreshRequest`, `Permit::Models::PdpDataRefreshResponse` |
| `RelationshipTupleBlockRead`, `ResourceInstanceBlockRead`, `StrippedRelationBlockRead`, `TenantBlockRead` | `Permit::Models::RelationshipTupleSummary`, `Permit::Models::ResourceInstanceSummary`, `Permit::Models::RelationSummary`, `Permit::Models::TenantSummary` |

1.0 has a `Permit::Models::GroupRead` too. It is another class, without the users and the roles of
the group.

These fields and methods have another name, or are not there:

| Before | 1.0 |
| --- | --- |
| `extends` of a role | `extended_roles` |
| `object` of a relationship tuple, also of one that you create or delete | `object_key` |
| `object_id` of a relationship tuple | `object_uuid`, see [RUBY-1-16](#ruby-1-16--object_id-of-a-relationship-tuple-is-not-the-id-of-the-object) |
| `env_id`, `org_id` of an audit log | `environment_id`, `organization_id` |
| `env` of an API key | `environment` |
| `access_request_details` of an access request or an operation approval | `details` |
| `element_config_id` of these details | `elements_config_id` |
| `_when` of a derived role or its rule | `settings` |
| `target_env` of a copy of an environment | `target_environment` |
| `new` of the target of such a copy | `new_environment` |
| `element_bearer_token` of a login to Permit Elements | `elements_token` |
| `reason` of an audit log | None |
| `autogenerated` of a condition set | None |
| `created_by_member` of an API key | None |
| `client_secret` of a PDP configuration | None |
| `to_hash`, `to_body` | `to_h` |
| `build_from_hash` | None. Pass the Hash to the method. |

### RUBY-1-26 · Calls without a replacement

1.0 has the calls that an application needs at run time and to manage its policy. These calls of
`OpenapiClient` have no method in it:

| Before | What to do |
| --- | --- |
| `AuthenticationApi`: `login`, `dev_login`, `login_elements`, `logout_get`, `logout_post`, `me`, `switch_organization` | These are for the session of a browser. To log a user in to Permit Elements, use `permit.elements.login_as`. |
| `UsersElementsDataApi`: `elements_list_users`, `elements_create_user`, `elements_delete_user`, `elements_list_roles`, `elements_assign_role_to_user`, `elements_unassign_role_from_user`, `set_config_active` | These are for the session of a Permit Element. On your server, use `permit.users`, `permit.roles` and `permit.role_assignments`. |
| `AuditElementsDataApi`: `elements_list_audit_logs` | Use `permit.audit_logs`. |
| `ElementsConfigsApi`: `get_elements_config_runtime`, `get_elements_type_config`, `update_elements_type_permissions` | Use `permit.elements_configs`. |
| `RolesApi`: `add_parent_role`, `remove_parent_role` | Set `extended_roles` with `permit.roles.update`. |
| `ResourceRolesApi`: `add_parent_resource_role`, `remove_parent_resource_role` | Set `extended_roles` with `permit.resource_roles.update`. |
| `DecisionLogsApi`: `list_pdp_decision_logs` | Use `permit.audit_logs`. |
| `DecisionLogsIngressApi`: `insert_opa_decision_logs` | The PDP sends these. An application does not need the call. |
| `OrganizationsApi`: `create_organization`, `get_organization`, `get_active_organization`, `list_organizations`, `update_organization`, `delete_organization`, `invite_members_to_organization`, `list_organization_invites`, `cancel_invite` | Use the dashboard. The [documentation][docs] describes the REST API. |
| `MembersApi`: `get_authenticated_member`, `get_organization_member`, `list_organization_members`, `update_organization_member`, `delete_organization_member` | The same |
| `PolicyGitRepositoriesApi`: `create_policy_repo`, `get_policy_repo`, `get_active_policy_repo`, `list_policy_repos`, `activate_policy_repo`, `disable_active_policy_repo`, `delete_policy_repo` | The same |
| `PolicyDecisionPointsApi`: `get_pdp_config_values`, `rotate_pdp_api_key`, `get_authenticating_pdp_config_values`, `get_authenticating_pdp_config_values_legacy` | Use the dashboard. |
| `OPALDataApi`: `get_all_data`, `get_data_for_role`, `get_data_for_user`, `get_data_for_set_rule` | The PDP uses these calls. An application does not need them. |
| `PolicyApi`: `get_opal_data_sources`, `get_opal_data_sources_opal_data_config_get` | The same |
| `InstructionsApi`: `list_language_instructions` | See the [documentation][docs]. |
| `DefaultApi`: all its calls | An application does not need them. |

Before:

```ruby
roles.add_parent_role(project, environment, 'editor', 'viewer')
```

1.0:

```ruby
permit.roles.update('editor', extended_roles: ['viewer'])
```

The list replaces the stored one, so name every role that the role extends.

### RUBY-1-27 · Tests of your application

1.0 sends its requests with `Net::HTTP`. Tools that replace it, such as WebMock, catch the requests.
A stub of Typhoeus or of an old class does not.

Before:

```ruby
Typhoeus.stub(%r{/v2/facts/.*/users/alex}).and_return(Typhoeus::Response.new(code: 404))
```

1.0:

```ruby
require 'permit-sdk'
require 'webmock/rspec'

RSpec.describe 'The access to a report' do
  it 'is open for a reader' do
    stub_request(:post, 'http://pdp.test/allowed').to_return_json(body: { allow: true })
    permit = Permit::Client.new(api_key: 'test', pdp_url: 'http://pdp.test', max_retries: 0)

    expect(permit.check('alex', 'read', 'document:q3')).to be(true)
  end
end
```

- With `max_retries: 0`, a test of a failure does not wait for repeats.
- Before its first call to the Permit API, a client asks for the scope of the API key. Give it the
  options `project` and `environment`, and it does not.
- To test your own code without HTTP, pass it an object with the same methods, such as
  `instance_double(Permit::Client, check: true)`.

## Verify the upgrade

1. Run the tests of the application. Search the code again for `Permit.new`, `OpenapiClient` and
   `typhoeus`.
2. Test a user who is allowed, a user who is denied, and a PDP that can't be reached. The last one
   must not give access.
3. In a test environment, sync a user, assign a role and make a check, with the settings that the
   application has in production.

[skill]: .agents/skills/permit-ruby-migrate/SKILL.md
[docs]: https://docs.permit.io
