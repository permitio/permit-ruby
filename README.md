# Permit.io Ruby SDK

Use the Ruby SDK to check whether a user may do an action on a resource. The client asks your Permit
policy decision point (PDP) for each decision. It can also save users, assign roles and manage the
rest of your environment through the Permit API.

![Permit.io Ruby SDK](imgs/Ruby.png)

[Install](#install) · [First check](#check-your-first-permission) ·
[Permission checks](#permission-checks) · [Failures](#when-a-call-fails) ·
[Users and roles](#users-and-roles) · [Settings](#settings) ·
[Rails](#rails-threads-and-workers) · [Examples](#examples) · [API reference][reference] ·
[Changelog](CHANGELOG.md) · [Migration guide](MIGRATION.md)

## Install

The gem is `permit-sdk`, and [RubyGems][gem] lists its published versions. It needs Ruby 3.3 or
later, and is tested on Ruby 3.3, 3.4, 4.0 and 4.1. It is not tested on JRuby or TruffleRuby.

Add it to your `Gemfile` and run `bundle install`:

```ruby
gem 'permit-sdk', '~> 1.0'
```

- **C compiler.** The SDK uses one other gem, `json` 2.21.2 or later, and Bundler compiles it. A
  small Docker image such as `ruby:4.0-slim` has no compiler. Install the package `build-essential`
  there, or `build-base` on Alpine.
- **Without Bundler,** run `gem install permit-sdk`, and require `permit-sdk` before `json`. Ruby
  otherwise loads its own version of `json`. If that one is too old, `require 'permit-sdk'` raises a
  `LoadError` that says so.
- **From version 0.0.4 or older:** the client has another API now. Follow the
  [migration guide](MIGRATION.md).

## Check your first permission

1. **Say who may do what.** In the [Permit dashboard][dashboard], create a resource `document` with
   an action `read`, and a role `viewer` that may do it. Create a user with the key `alice`, and
   give this user the role in the tenant `default`.

2. **Set the API key.** Copy the API key of the environment from the dashboard. It is a secret, so
   keep it on your server and out of your code:

   ```sh
   export PERMIT_API_KEY='<the API key>'
   ```

3. **Start a PDP.** It runs next to your application, and holds a copy of your policy and data:

   ```sh
   docker run --detach --publish 127.0.0.1:7766:7000 \
     --env PDP_API_KEY="$PERMIT_API_KEY" permitio/pdp-v2:latest
   ```

   It needs some seconds to load them, and a check before that fails. To try the SDK without Docker,
   run `export PERMIT_PDP_URL=https://cloudpdp.api.permit.io` instead. This PDP
   [does less](#choose-a-pdp).

4. **Ask for a decision.** Save this as `check.rb`, next to your `Gemfile`:

   ```ruby
   require 'permit-sdk'

   permit = Permit::Client.new

   puts permit.check('alice', 'read', 'document') ? 'Allowed' : 'Denied'
   ```

5. **Run it** with `bundle exec ruby check.rb`. It prints `Allowed`. Take the role from the user, and
   it prints `Denied` as soon as the PDP has the change.

`Permit::Client.new` reads the API key from `PERMIT_API_KEY`, and looks for the PDP at
`http://localhost:7766` if `PERMIT_PDP_URL` is not set. You can also pass both, as in
`Permit::Client.new(api_key: key, pdp_url: url)`. [Settings](#settings) has the others.

In an application, create one client and keep it, because it holds the connections. All threads can
use it. Take the key of the user from the session that you authenticated, and not from the request.

These words are in all of the SDK:

| Word | Meaning | In the examples |
| --- | --- | --- |
| User | Somebody or something that acts, with a key that your application chooses | `alice` |
| Action | What a user can do | `read` |
| Resource | What the user does it to: a type, or one object of the type | `document`, `document:report-7` |
| Tenant | A customer or a team of your application, whose data is separate from that of others. A new environment has one with the key `default`. | `acme` |
| Role | A set of permissions. A user has it in a tenant or on one object. | `viewer` |
| Environment | A policy and data of its own, such as one for tests and one for production | `staging` |
| PDP | The policy decision point, which answers the checks for one environment | |

## Permission checks

`check` answers with `true` or `false`. A user is a key, or a Hash with a key and attributes. A
resource is a text or a Hash:

```ruby
alice = { key: 'alice', attributes: { department: 'finance' } }
report = { type: 'document', key: 'report-7', tenant: 'acme' }

if permit.check(alice, 'read', report, context: { ip: '192.0.2.7' })
  puts 'Alice may read the report'
end
```

| Resource | What the check is about |
| --- | --- |
| `'document'` | The resource type, in the default tenant |
| `'document:report-7'` | One object, in the default tenant |
| `{ type: 'document', tenant: 'acme' }` | The resource type, in the tenant `acme` |
| `{ type: 'document', key: 'report-7', tenant: 'acme' }` | One object, in the tenant `acme` |

- **Tenant.** A resource that names no tenant is in the default tenant of the client. That is
  `default`, unless you set another one. If your application has several tenants, create the client
  with `default_tenant: nil`. A check without a tenant then raises an `ArgumentError`, so you notice
  one that you forgot. The PDP counts the roles that the user has in the tenant that you name, and
  does not check that the object is in it. Take the tenant from your own data, and not from the
  request.
- **Attributes** of the user and the resource count for this check only, and don't change what
  Permit has stored. Take them from data that you trust. The rules for the values are in
  [Attributes](#attributes).
- **Context** is what your own policy code can read about the request, such as an IP address. The
  conditions of user sets and resource sets can't read it. For a condition, send the value as an
  attribute of the user or the resource. The setting `context` of the client adds the same values
  to every check.
- **Keys** are texts. A Symbol counts as its text, and any other object raises an `ArgumentError`.
  For the ID of a record, write `user.id.to_s`.
- **Names** in a Hash can be Symbols or Strings. A name that the SDK does not know raises an
  `ArgumentError`, so a misspelled `tenant` never becomes a check in the default tenant.
- **Braces.** Always write them around a Hash. Ruby otherwise takes its fields for keywords of
  `check`, and raises an `ArgumentError`.

### Many objects

`filter_objects` takes a list, and returns the entries that the user may act on. It sends one
request. The block says which resource each entry is:

```ruby
reports = [{ id: 7, title: 'Budget' }, { id: 8, title: 'Salaries' }]

readable = permit.filter_objects('alice', 'read', reports) do |report|
  { type: 'document', key: "report-#{report[:id]}", tenant: 'acme' }
end

puts readable.map { |report| report[:title] } # Budget
```

`bulk_check` makes different checks with one request. The answers are in the order of the checks:

```ruby
may_read, may_delete = permit.bulk_check(
  [
    { user: 'alice', action: 'read', resource: 'document:report-7' },
    { user: 'alice', action: 'delete', resource: 'document:report-7' }
  ]
)
```

If one answer can't be read, the whole call raises. The PDP limits the size of a request, so split a
list with many thousands of entries, for example with `each_slice`.

### Other questions

What a user may do, and where:

```ruby
# All tenants and objects, or only some of them.
permit.get_user_permissions('alice', tenants: ['acme']).each do |object, found|
  puts "#{object}: #{found.permissions.join(', ')}" # __tenant:acme: document:read
end

# The tenants in which alice has a role.
permit.get_user_tenants('alice').each { |tenant| puts tenant.key } # acme

# The tenants in which alice may read documents. Only the PDP container answers this.
permit.check_in_all_tenants('alice', 'read', 'document').each { |tenant| puts tenant.key } # acme
```

Who may do something:

```ruby
report = { type: 'document', key: 'report-7', tenant: 'acme' }

permit.get_authorized_users('read', report).users.each_key { |user| puts user } # alice
```

Whether a user may send an HTTP request. The URL mapping rules of your environment say which action
and resource it is, and the PDP denies a URL without a rule. Only the PDP container answers this:

```ruby
url = 'https://app.example.com/documents/report-7'

puts 'No access' unless permit.check_url('alice', 'GET', url, tenant: 'acme')
```

`get_local_role_assignments` and `get_all_local_role_assignments` read the role assignments that the
PDP container holds. They are data and not a decision, so use `check` to allow something.

[Decisions](docs/decisions.md) says how the client reads each reply of the PDP, and what the PDP
leaves out.

### AuthZEN

`permit.auth_zen` asks the same kinds of questions in the terms of the AuthZEN standard:

```ruby
decision = permit.auth_zen.evaluation(
  subject: { type: 'user', id: 'alice' },
  action: 'read',
  resource: { type: 'document', id: 'report-7', tenant: 'acme' }
)

puts 'Alice may read the report' if decision.allowed?
```

**Always ask `allowed?`.** `evaluation` returns an object and not `true` or `false`, because the
reply also has a context. In Ruby an object is always true, so `if decision` runs also if the PDP
denies the action. For the list that `evaluations` returns, write `all?(&:allowed?)`.

These calls never use the default tenant of the client. Name the tenant of each resource.
[This example](examples/auth_zen.rb) has more.

## When a call fails

**Every call that fails raises an error.** `false` always means that the PDP denied the action. If
the PDP can't be reached, or its reply is not a decision, `check` raises and does not return
`false`. Keep the data protected then. To treat a failed check as a denial, rescue `Permit::Error`:

```ruby
def may_read?(permit, user, resource)
  permit.check(user, 'read', resource)
rescue Permit::Error => e
  warn "No access, because the check failed: #{e.message}"
  false
end
```

| Error | Meaning |
| --- | --- |
| `Permit::Error` | Any failed call. All errors below inherit from it. `operation` names the call. |
| `Permit::ApiError` | An error reply. It has `status`, `code`, `detail`, `request_id` and, for some errors, more in `additional_info`. |
| `Permit::UnauthorizedError`, `Permit::ForbiddenError`, `Permit::NotFoundError`, `Permit::ConflictError` | An `ApiError` with status 401, 403, 404 or 409 |
| `Permit::ValidationError` | An `ApiError` with status 422. `errors` names the fields that were not accepted. |
| `Permit::RateLimitedError` | An `ApiError` with status 429. `retry_after` has the seconds to wait, if the server says so. |
| `Permit::ServerError` | An `ApiError` with a status from 500 to 599 |
| `Permit::ConnectionError` | No complete reply. The server can still have carried out the request. |
| `Permit::TimeoutError` | A `ConnectionError`, because the call reached its time limit |
| `Permit::UnexpectedResponseError` | A reply that the client can't use, such as a redirect or a decision that is missing |

Rescue the ones that your application can act on:

```ruby
begin
  permit.users.update('alice', email: 'alice@example.com')
rescue Permit::NotFoundError
  permit.users.create(key: 'alice', email: 'alice@example.com')
rescue Permit::ValidationError => e
  e.errors.each { |error| puts "#{error.location}: #{error.message}" }
end
```

**A mistake in the call itself is no `Permit::Error`.** A blank key, an unknown field or a setting
that is not valid raises an `ArgumentError`, and nothing is sent. A call that this client cannot
make, such as one after `close`, raises a `Permit::StateError`. So a `rescue` for failed calls does
not hide a mistake in your program.

No error has the API key in its message.

### Time limits and repeats

A call takes at most 30 seconds, with all of its attempts and waits. Set a shorter limit for the PDP
where a user waits for the check:

```ruby
permit = Permit::Client.new(timeout: 10, pdp_timeout: 2, max_retries: 2)

# The same connections, with another limit for this call.
allowed = permit.with_timeout(0.5).check('alice', 'read', 'document')
```

Before it raises, the client sends a request again up to 3 times if that is safe. A check, a read, a
delete, assigning a role and creating a relationship tuple are safe to repeat, also after a server
error or a lost reply. Any other `create`, and an `update`, are repeated only after status 429, when
the server refused them. `max_retries: 0` turns the repeats off. The
[complete rules](docs/http-client.md#sending-a-request-again) are in the page about the HTTP client.

If a request to delete one object fails without a clear answer, and the next attempt finds no such
object, the delete succeeds.

You can also end a call from outside, with `Timeout.timeout` or `Thread#kill`. `with_timeout` is
better, because its error names the call and says what to look at.

## Users and roles

Save a user when they log in, and give them a role in a tenant:

```ruby
# Once for each customer. It raises a ConflictError if there is already a tenant acme.
permit.tenants.create(key: 'acme', name: 'Acme Inc.')

# At each login.
result = permit.users.sync(key: 'alice', email: 'alice@example.com', first_name: 'Alice')
puts 'Welcome!' if result.created?
permit.users.assign_role('alice', role: 'viewer', tenant: 'acme')

permit.users.get_assigned_roles('alice').each do |assignment|
  puts "#{assignment.role} in #{assignment.tenant}" # viewer in acme
end

# When alice leaves the team.
permit.users.unassign_role('alice', role: 'viewer', tenant: 'acme')
```

`sync` creates the user, or updates the one with the same key. A field that you leave out stays as
it is, and `sync` never removes a role.

The fields of a new or changed object are keywords, as above, or one Hash, as in
`permit.users.create({ key: 'alice' })`. A misspelled field raises an `ArgumentError` with the names
that exist, before anything is sent.

A reply is an object of `Permit::Models`, with a method for each field. It cannot change. `to_h`
gives its fields as a Hash, and `to_json` as JSON with the names of the API. Times are `Time`
objects in UTC, and enum values are Strings.

### Resources and roles in code

You can set up the resources and roles in the dashboard, as for the first check, or in code:

```ruby
permit.resources.create(key: 'invoice', name: 'Invoice', actions: { read: {}, pay: {} })

permit.roles.create(key: 'accountant', name: 'Accountant', permissions: ['invoice:read'])
permit.roles.assign_permissions('accountant', ['invoice:pay'])
```

A permission is a resource and one of its actions. `assign_permissions` and `remove_permissions`
change some permissions of a role, and an `update` with `permissions` replaces all of them.
[Examples](#examples) has the other parts of a policy, such as roles on single objects and rules on
attributes.

### Lists

`list` reads one page, and `all` reads all of them. The loop asks for the next page when it gets
there, so each step can raise:

```ruby
page = permit.users.list(role: 'viewer', page: 1, per_page: 50)
puts "#{page.items.size} of #{page.total_count}" # 2 of 2
page.each { |user| puts user.key }

permit.users.all.each { |user| puts "#{user.key}: #{user.email || 'no email'}" }

# This reads no more pages than it needs.
first = permit.users.all.first(5)
```

A page has 30 items if you don't say `per_page`. `total_count` and `page_count` are nil for a list
whose reply has no counts. Both a page and `all` are `Enumerable`, so `map`, `select`, `each_slice`
and `lazy` work.

**Ask `empty?` whether a list has items.** `present?` and `blank?` of Rails ask that too. A page and
`all` are objects, so an `if` alone takes them for true, also without items. `all.empty?` reads the
first page, and the next loop starts with that page and does not read it again. To decide whether a
user may do something, use `check` and not a list of roles.

### nil, and a value that is not set

In an update, a field that you leave out stays as it is, and `nil` clears it:

```ruby
# The first name changes, the last name is cleared, and the email stays as it is.
permit.users.update('alice', first_name: 'Ann', last_name: nil)
```

What `nil` does depends on where it is, and the doc of each field says it:

| `nil` in | Does |
| --- | --- |
| A field of an update that can be cleared | It clears the stored value. |
| `email`, `first_name` and `last_name` of a new user, and `description` in most calls that create something | It is left out, so you can pass a value that may be missing. |
| `key`, `first_name` and `last_name` of a new invite, `attributes` of its approval, and a few other fields that can be empty | It is sent, and means that there is no value. |
| Any other field, and the key or tenant of a resource in a check | It raises an `ArgumentError`. |
| A filter of a list. An empty Array counts the same. | It raises an `ArgumentError`. |

The last two rows protect you from a lookup that found nothing. Without them, `list(role: nil)`
would list every user. The `key` of an invite does not have this protection: check it before the
call, if the invite needs one.

A blank text is refused too, as a filter, and as the tenant or the resource instance of a role. Only
`role` in `users.list` and `tenants.list_tenant_users` can be an empty text, which finds the users
without a role.

To leave out a filter that is `nil`, use `compact`:

```ruby
filters = { role: ENV.fetch('ROLE', nil), search: 'example.com' }

# Without a role, this lists the users of all roles.
users = permit.users.list(**filters.compact)
```

`Permit::UNSET` says the same for one value: `list(role: role || Permit::UNSET)`. It is the default
of the filters, and of the fields of an object that you can leave out. Most other options, such as
`per_page`, `context` and `timeout`, have a default of their own, and raise an `ArgumentError` for
`Permit::UNSET`.

### Attributes

Attributes are a Hash. A value can be a text, a number, `true`, `false`, `nil`, an Array or another
Hash:

```ruby
permit.users.sync(
  key: 'alice',
  attributes: { level: 3, teams: %w[finance audit], address: { country: 'NL' } }
)

level = permit.users.get('alice').attributes['level'] # 3
```

- In a reply, the names are Strings, also those that you sent as Symbols.
- New attributes in a `sync` or an `update` replace all old ones, so send every one that has to
  stay.
- Any other object raises an `ArgumentError`. For a `Time`, write `time.iso8601`.
- An Integer that Permit stores has to fit into 64 bits. Send a longer one as a text.

### See a change in the next check

A PDP gets each change from Permit a moment after the API call returns. A check right after a write
can still use the old data. If your application needs the change at once, send facts through the PDP
container and let it wait:

```ruby
permit = Permit::Client.new(facts_via_pdp: true, wait_for_sync: 5, sync_policy: :fail)

permit.users.assign_role('alice', role: 'viewer', tenant: 'default')
allowed = permit.check('alice', 'read', 'document') # The PDP knows the role now.
```

- **What goes through the PDP:** calls for users, tenants, role assignments, resource instances and
  relationship tuples, except `users.get_assigned_roles`. The container sends each one on to the
  API. All other calls go to the API directly.
- **What waits:** creating, updating or syncing a user, assigning or unassigning a role, creating a
  tenant, creating or updating a resource instance, and creating a relationship tuple. No other call
  waits. For a user with role assignments, the wait is for the user, and a role can come later. To
  wait for a role, assign it by itself.
- **How long:** the seconds of `wait_for_sync` are added to the time limit of the call. For another
  wait in one place, use `permit.users.wait_for_sync(10)`. It returns a copy of the service, on which
  a call that does not wait raises a `Permit::StateError`. Without `wait_for_sync`, the container
  waits up to 10 seconds by default, and the time limit stays the same. Keep the wait well below 60
  seconds: by default, the container then ends the call with status 502, also if Permit made the
  change.
- **If the change takes longer:** with `sync_policy: :fail` the call raises a `Permit::ApiError`
  with status 424, although Permit has made the change. With `:ignore` it returns as usual. Without
  a policy, the settings of the container decide. By default that is `:ignore`.
- **Other PDPs:** the writes above reach the container, and others with the same PDP configuration.
  Except for the removal of a role, Permit does not send them to PDPs of the environment with
  another configuration, which can use the old data until they read all their data again. If you
  have such PDPs, leave `facts_via_pdp` off.
- **Which environment:** always that of the API key that the container has. The scope of the client
  does not apply.
- **Which PDP:** only the container. The cloud PDP does not serve these calls. A container before
  version 0.9.17 uses only the last value of a filter with several values, such as `user:` of
  `role_assignments.list`, and gives no error. With such a container, make one call for each value.
- **Which keys:** a call that names an object by its key, such as `permit.users.get`, then raises an
  `ArgumentError` for a key that holds a backslash, `?`, `#` or an escape such as `%20`, or that ends
  with `;`. The container could take it for another key. For an object with such a key, pass its ID.

### Another project or environment

The client acts on the project and environment of its API key. If the key can reach others,
`with_scope` returns a client for one of them, on the same connections:

```ruby
staging = permit.with_scope('my-project', 'staging')

puts staging.users.get('alice').key
```

**The scope is only for calls to the Permit API.** It does not change decisions:
`staging.check(...)` asks the same PDP, which decides with the data of its own environment. To check
permissions in another environment, create a client with the URL of a PDP for it.

With `facts_via_pdp`, the calls for facts of a client from `with_scope` raise a
`Permit::StateError`, because the PDP would act on the wrong environment. Use a client without
`facts_via_pdp` for them.

## Settings

All settings are keywords of `Permit::Client.new`. A value in code wins over the environment
variable, and an empty variable counts as not set. The client checks all settings when you create
it, and sends nothing then. `nil` for `api_key`, `api_url` or `pdp_url` raises an `ArgumentError`,
because it is nearly always a setting that is missing.

| Setting | Environment variable | Default |
| --- | --- | --- |
| `api_key` | `PERMIT_API_KEY` | None, required |
| `pdp_url` | `PERMIT_PDP_URL` | `http://localhost:7766` |
| `api_url` | `PERMIT_API_URL` | `https://api.permit.io` |
| `timeout`, or `api_timeout` and `pdp_timeout` | | 30 seconds for a whole call |
| `max_retries` | | 3 further attempts |
| `max_backoff` | | At most 5 seconds between two attempts |
| `project`, `environment` | | Those of the API key |
| `default_tenant` | | `default`. With `nil`, a check without a tenant raises. |
| `context` | | None. Every decision sends it to the PDP. |
| `facts_via_pdp`, `wait_for_sync`, `sync_policy` | | Off. See [See a change in the next check](#see-a-change-in-the-next-check). |
| `ca_file` | | The certificates of the system. See [TLS](docs/http-client.md#tls). |
| `logger` | | None |

The first call that needs the project and environment asks the API which ones the key has. That is
one more request for each client. With `project` and `environment`, the client does not have to ask.
Checks never need them. `permit.get_scope` asks for them too, so it is a way to test an API key.

A client can't change. `with_timeout` and `with_scope` return another one on the same connections.
[The HTTP client](docs/http-client.md) describes connections, proxies, certificates and limits.

### Log

The client logs nothing by default. The setting `logger` takes a `Logger`, or any object with the
methods `debug?`, `debug` and `warn`:

```ruby
require 'logger'

permit = Permit::Client.new(logger: Logger.new($stdout, level: :debug))
```

Each request is one line with the level `debug`, such as
`get_user GET /v2/facts/{proj_id}/{env_id}/users/{user_id}: status 200, attempt 1, 12 ms`. No line
has a key, a header or a body. Settings that look wrong give a warning. An error in the logger does
not change the call.

From Ruby 4.0 on, `logger` is a gem of its own. If Bundler does not find it, add `gem 'logger'` to
your `Gemfile`. A Rails application has it already.

### Personal data and secrets

A model hides emails, names and attributes when you print it:

```ruby
alice = permit.users.get('alice')

puts alice # #<Permit::Models::UserRead ... email=[REDACTED], ... key="alice", ...>
```

It still shows the keys, so use keys that say nothing about a person. **`to_h`, `as_json` and
`to_json` show the personal data**, and so do `JSON.generate`, `render json:` of Rails, and a tool
that reads instance variables, such as `to_yaml`. For a log or a reply of your own, pick single
fields, such as `alice.as_json.slice('key', 'created_at')`. The options `only` and `except` of Rails
do not work for a model.

A credential in a reply, such as the secret of an API key, is a `Permit::Secret`. No form shows it,
also not JSON, and `reveal` returns it.

The message of a `Permit::Error` quotes what the API or the PDP answered. The SDK takes out every
credential, and leaves the rest. So the message can repeat a value that you sent, such as an email.
If the API refuses `user_invites.approve` with status 400, the message does not repeat its text,
which can have personal data. `detail` of the error has it.

## Rails, threads and workers

Create one client for the whole application in `config/initializers/permit.rb`:

```ruby
PERMIT = Permit::Client.new(logger: Rails.logger)
```

`new` raises if there is no API key. If a build step such as `assets:precompile` loads your
application, set `PERMIT_API_KEY` to any value there. The client sends nothing when it starts.

In a controller, a denial and a failed check are different answers:

```ruby
class ReportsController < ApplicationController
  rescue_from Permit::Error, with: :no_decision

  def show
    report = Report.find(params[:id])
    resource = { type: 'document', key: report.id.to_s, tenant: report.account_key }
    return head :forbidden unless PERMIT.check(current_user.id.to_s, 'read', resource)

    render plain: report.title
  end

  private

  def no_decision(error)
    logger.error("No access, because a call to Permit failed: #{error.message}")
    head :service_unavailable
  end
end
```

- **Threads.** All threads can share the client. Each call blocks its thread until it has the reply
  or the time limit is over, and has a connection of its own while it runs.
- **Fork.** The client also works after a `fork`, such as in the workers of Puma or a background
  job. Each process opens its own connections.
- **Background jobs.** Use the same constant. Don't pass the client as an argument of a job, because
  it can't be stored.
- **Fibers.** The client is not tested with a fiber scheduler, such as that of Falcon.
- **Closing.** `permit.close` ends the connections. You need it only if you create clients and throw
  them away. A later call on a closed client raises a `Permit::StateError`.

### Tests of your application

In RSpec, a double of the client can allow, deny or fail:

```ruby
class ReportAccess
  def initialize(permit)
    @permit = permit
  end

  def read?(user, report)
    @permit.check(user, 'read', { type: 'document', key: report, tenant: 'acme' })
  rescue Permit::Error
    false
  end
end

RSpec.describe ReportAccess do
  let(:permit) { instance_double(Permit::Client) }

  it 'asks for the report in its tenant' do
    allow(permit).to receive(:check).and_return(true)

    expect(described_class.new(permit).read?('alice', 'report-7')).to be(true)
    expect(permit).to have_received(:check)
      .with('alice', 'read', { type: 'document', key: 'report-7', tenant: 'acme' })
  end

  it 'gives no access without a decision' do
    allow(permit).to receive(:check).and_raise(Permit::ConnectionError)

    expect(described_class.new(permit).read?('alice', 'report-7')).to be(false)
  end
end
```

Or use a real client. WebMock can answer its requests, and so can a local HTTP server that you set
as `pdp_url` and that answers `{"allow": true}`.

## Examples

The client has a method for each part of the API, and each has a short program to start from. The
tests of this repository run these programs against a local server that stands in for Permit.
[check.rb](examples/check.rb) shows a permission check that fails safely.

| | Methods, each with its example |
| --- | --- |
| People | [`users`](examples/users.rb), [`tenants`](examples/tenants.rb), [`role_assignments`](examples/role_assignments.rb), [`groups`](examples/groups.rb), [`user_invites`](examples/user_invites.rb), [`user_attributes`](examples/user_attributes.rb) |
| Objects | [`resource_instances`](examples/resource_instances.rb), [`relationship_tuples`](examples/relationship_tuples.rb) |
| Policy | [`resources`](examples/resources.rb), [`resource_actions`](examples/resource_actions.rb), [`resource_action_groups`](examples/resource_action_groups.rb), [`resource_attributes`](examples/resource_attributes.rb), [`resource_relations`](examples/resource_relations.rb), [`roles`](examples/roles.rb), [`resource_roles`](examples/resource_roles.rb), [`condition_sets`](examples/condition_sets.rb), [`condition_set_rules`](examples/condition_set_rules.rb), [`policy_guards`](examples/policy_guards.rb) |
| Account | [`projects`](examples/projects.rb), [`environments`](examples/environments.rb), [`api_keys`](examples/api_keys.rb) |
| PDPs | [`auth_zen`](examples/auth_zen.rb), [`audit_logs`](examples/audit_logs.rb), [`pdps`](examples/pdps.rb), [`proxy_configs`](examples/proxy_configs.rb) |
| Permit Elements | [`elements`](examples/elements.rb), [`elements_configs`](examples/elements_configs.rb), [`access_requests`](examples/access_requests.rb) |

Some parts are early access: the API may change, and this client with it, also in a minor release.
These are `policy_guards`, `access_requests`, `elements_configs`, `elements` apart from `login_as`,
and the calls of `groups` that list the users, roles, children or parents of a group.

## Choose a PDP

The PDP container runs next to your application. The cloud PDP, `https://cloudpdp.api.permit.io`,
needs no setup and does less:

| | Container | Cloud PDP |
| --- | --- | --- |
| `check`, `bulk_check`, `filter_objects`, `get_user_permissions`, `get_user_tenants`, `get_authorized_users`, `auth_zen` | Yes | Yes |
| `check_in_all_tenants`, `check_url`, `get_local_role_assignments` | Yes | No. They raise a `Permit::NotFoundError`. |
| Attribute-based rules (ABAC) | Yes | **No, and the reply does not say so.** A check then ignores these rules. |
| `facts_via_pdp` and `wait_for_sync` | Yes | No. The client gives the logger a warning when you create it. |

The container needs the API key of the same environment as your client. Use `https:` for a PDP on
another machine, because each request holds the API key. The [PDP guide][pdp] shows how to run it in
production.

## Help

- The [API reference][reference] describes every class and method.
- Read the [Permit documentation][docs], or [report a bug][issues]. Report a security issue
  [privately](SECURITY.md).
- To change the SDK, see [Contributing](CONTRIBUTING.md).

Licensed under [Apache 2.0](LICENSE).

[dashboard]: https://app.permit.io/
[docs]: https://docs.permit.io/
[gem]: https://rubygems.org/gems/permit-sdk
[issues]: https://github.com/permitio/permit-ruby/issues
[pdp]: https://docs.permit.io/how-to/deploy/deploy-to-production/
[reference]: https://permitio.github.io/permit-ruby/file.reference.html
