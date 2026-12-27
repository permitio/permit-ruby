# Add an API operation

Each operation that the SDK offers is one method of a service, such as `permit.users.create`. This
page shows how to add one.

## The spec kit comes first

`api-specs/` says which operations there are, and how each one behaves. Its
[README](../api-specs/README.md) describes the files. For a new operation:

1. Set the `status` in `api-specs/specs/operations.json` to `covered`. The names in `service` and
   `method` become the names in Ruby, in snake case: `users.bulkCreate` is
   `permit.users.bulk_create`.
2. Add its texts, arguments and filters to `calls.json`, and its models to `models.json`.
3. Write the generated files:

   ```sh
   python3 api-specs/kit.py ir
   python3 api-specs/kit.py models
   python3 api-specs/kit.py cases
   ```

`models` writes the routes in `lib/permit/generated/routes.rb` and the classes in
`lib/permit/generated/models/`, each with its types in `sig/`. Never change these files yourself.

## The service

A service is a class in `lib/permit/services/`. This is a part of `users.rb`, without the comments:

```ruby
module Permit
  module Services
    class Users < Internal::Service
      include Internal::WaitsForSync

      def list(include_resource_instance_roles: false, role: UNSET, search: UNSET,
               search_operator: UNSET, page: 1, per_page: nil)
        page(Routes::USERS_LIST, Models::UserRead, page, per_page,
             filters: { include_resource_instance_roles:, role:, search:, search_operator: })
      end

      def all(include_resource_instance_roles: false, role: UNSET, search: UNSET,
              search_operator: UNSET, page: 1, per_page: nil)
        pages(Routes::USERS_LIST, Models::UserRead, page, per_page,
              filters: { include_resource_instance_roles:, role:, search:, search_operator: })
      end

      def get(user) = one(Routes::USERS_GET, Models::UserRead, keys: { user_id: user })

      def create(user = UNSET, **fields)
        one(Routes::USERS_CREATE, Models::UserRead,
            body: body(Models::UserCreate, user, fields, 'user'))
      end

      def delete(user) = none(Routes::USERS_DELETE, keys: { user_id: user })

      def bulk_delete(users)
        none(Routes::USERS_BULK_DELETE, body: { 'idents' => texts(users, 'users') })
      end
    end
  end
end
```

The base class `Internal::Service` has everything that a method needs:

| Helper | Use |
| --- | --- |
| `one(route, type, **parts)` | Makes a call and returns its value, a model or an Array of them |
| `none(route, **parts)` | Makes a call that returns nothing |
| `page`, `pages` | One page of a list, and the iterator over all of them |
| `body(model, value, fields, name)` | The body from a model, a Hash or keywords |
| `bodies(model, values, name)` | The body from an Array of models or Hashes |
| `texts(values, name)` | The body from an Array of keys |
| `token(value)` | A credential of the caller that replaces the API key, for `bearer:` |
| `waiting(wait)` | The query and the extra time of a call that waits for its result |

`type` is a class such as `Models::RoleRead`. For an Array it is
`Types.list(Types.model { Models::ConditionSetRead })`.
`parts` are `keys:`, `query:`, `body:`, `headers:`, `bearer:`, `secrets:`, `possible_secrets:` and
`extra_time:`.

- **Keys.** Pass them by the names in the path, as the caller gave them. The core refuses a blank
  key, encodes the others, and fills in the project and the environment. Never build a path
  yourself.
- **Errors.** Rescue nothing. The core turns each failure into a public error with the name of the
  operation.
- **Credentials.** If a body has a credential, pass it in `secrets:` too. No error and no log line
  then shows it, even if the server sends it back, and one such as `Bearer x` is also hidden without
  its scheme. Use `possible_secrets:` for values that are mostly ordinary text: those with fewer
  than 8 characters stay as they are.

For a new service, also add the method to `lib/permit/client.rb`, the class to
`lib/permit/services.rb`, and both to `sig/`.

## The signature

`spec/registry_spec.rb` compares each method with these rules:

1. The arguments have the names of the spec kit, in snake case. A method has no second name.
2. The keys of the path come first, by position.
3. A body that is one object is `name = UNSET, **fields`, so a caller gives a model, a Hash or
   keywords. A body with a single list is an Array, by position.
4. Filters, `page:`, `per_page:`, `wait:` and `elements_token:` are keywords, with the name of the
   parameter in the request.
5. Several keys that are easy to mix up are keywords too: `config:`, `user:` and `tenant:` of
   `access_requests`, `user:` and `tenant:` of `elements.login_as`, and `tenant:` of `check_url`.
6. A list has two methods, `list` for one page and `all` for all of them, with the same parameters.
7. A method returns a model, an Array, a `Page`, a `Pages` or nil.

A filter that a caller can leave out is `UNSET`, and not nil. The core refuses nil as a filter, and
also an empty Array, because such a call would list everything. It refuses a blank text where
`refuses` in the spec kit has `blank`. The defaults of the others are `page: 1`, `per_page: nil`,
`wait: UNSET`, and `false` for a filter that is a switch.

## The texts

Take them from the spec kit, and write them for somebody who sees only this method. `rake doc` fails
if a public method has no text.

- `@param` for each parameter, `@return`, and `@raise` with `ArgumentError`, with each error that
  the spec kit names, and with `Error`
- For a filter: which items it leaves, and then what its value is
- For an operation of the stage `early-access`: "Early access: the API can change, and this method
  with it, also in a minor release."
- A sample if the call needs more than a key: lines that are indented by four spaces.
  `spec/comments_spec.rb` runs each one.

The types stand in `sig/permit/services/`, in a file with the name of the service.

## Facts

The services for users, tenants, role assignments, resource instances and relationship tuples send
their calls to the PDP container if the client has `facts_via_pdp: true`. The core picks the server,
so a method looks the same as any other. In `lib/permit/client.rb` such a service gets `@core.facts`
in place of `@core.api`.

These five services include `Internal::WaitsForSync`, which adds `wait_for_sync`. The PDP container
waits only for some changes, those with `waits: true` in the routes. The other calls raise a
`StateError` on a service that waits. Name the calls that can wait in the text of `wait_for_sync`.

## When to send again

The route has the rule, from `resend` in `operations.json`:

| Rule | Sent again after |
| --- | --- |
| `if_failed` | 429, 500, 502, 503, 504 and a lost connection |
| `if_refused` | 429 |
| `if_failed_or_conflict` | The same as `if_failed`, and 409 |
| `never` | Nothing |

After a failure other than 429, `if_failed` also repeats a 409, because the server can still be at
work on the first request.

- Reads are `if_failed`.
- A change can be `if_failed` only if the server answers the same request a second time with a
  success and changes nothing more. This must also hold while the first request still runs.
- An operation that does something new each time, such as rotating an API key, is `never`.
- If you are not sure that the server accepts the same request twice, use `if_refused`.

A delete without a body that gets a 404 after such a failure has done its work, and succeeds. With a
body, a 404 always raises.

## The tests

The shared cases in `api-specs/conformance/` check the request, the reply and the errors of each
method. `spec/support/dispatcher.rb` finds the method by its name, so there is nothing to write. Run
the cases of some services with the beginnings of their names:

```sh
CASES=users. bundle exec rspec spec/conformance_spec.rb
CASES=roles.,resourceRoles. bundle exec rspec spec/conformance_spec.rb
```

A spec in `spec/services/` has only what the cases cannot say, such as a rule for sending again that
depends on the body. It uses a server on a local port and the replies of the cases:

```ruby
require 'support/service_helpers'

RSpec.describe Permit::Services::Users do
  include_context 'with a stub server'

  it 'says that the user is new' do
    server.reply(201, reply_for('users.get/all'))

    expect(permit.users.sync(key: 'jane')).to be_created
  end
end
```

See the spec fail first: break the method, and run it.

## Before you commit

1. For a new service, add an example to `examples/`. It reads its settings from the environment, and
   deletes what it created.
2. Write the list of the public API again, and look at the change:

   ```sh
   bundle exec ruby scripts/api_snapshot.rb > api.txt
   ```

3. Run the checks:

   ```sh
   bundle exec rubocop
   bundle exec rake types doc kit
   bundle exec rspec spec/registry_spec.rb spec/api_snapshot_spec.rb
   ```
