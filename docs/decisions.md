# Decisions

How the client reads the replies of the PDP. `spec/unit/internal/decisions_spec.rb`,
`spec/unit/checks_spec.rb` and `spec/services/auth_zen_spec.rb` check the replies, the statuses and
the requests on this page.

## Rules

- A call allows only if the reply has the JSON value `true` in the field that the table names.
- A call denies only if that field is `false`. Anything else raises, so an error never looks like a
  decision.
- The SDK has no fallback value. An application that prefers one rescues `Permit::Error`, and returns
  `false` or an empty Array there.
- `result`, `debug` and `query` in a reply are never read. `result` can be `false` while `allow` is
  `true`.
- Names in a reply are matched exactly. A name that is there twice makes the reply invalid.
- `auth_zen.evaluation` and `auth_zen.evaluations` return objects, because the reply also has a
  context. In Ruby an object is always true. Ask `allowed?`.

## Replies with status 200 to 299

| Call | Reply | Outcome |
| --- | --- | --- |
| `check`, `check_url` | `{"allow": true}`, with any other fields | `true` |
| | `{"allow": false}`, with any other fields | `false` |
| | `allow` is missing, null, a text, a number, an object or a list | raises |
| | `allow` is only inside `result` or another field, is spelled `Allow`, or is there twice | raises |
| `bulk_check`, `filter_objects` | `{"allow": [...]}` with one decision for each check | each decision, in the order of the checks |
| | More or fewer decisions than checks | raises |
| | One decision that `check` would not accept | raises, for the whole call |
| | `allow` is missing, or is not a list | raises |
| | No checks | an empty Array, and no request |
| `check_in_all_tenants` | `{"allowed_tenants": [...]}`, each `{"allow": true, "tenant": {"key": ...}}` | the tenants, in the order of the reply |
| | An entry with `"allow": false` | the tenant is left out |
| | `{"allowed_tenants": []}` | an empty Array |
| | An entry without a valid `allow` or `tenant`, also if it denies | raises, for the whole call |
| | `allowed_tenants` is missing, or is not a list | raises |
| `get_user_tenants` | `[{"key": ..., "attributes": {...}}]` | the tenants, in the order of the reply |
| | `[]` | an empty Array |
| | A tenant without a key, or a reply that is not a list | raises |
| `get_user_permissions` | An object with `{"permissions": [...]}` for each tenant or resource | the permissions by object |
| | `{}` | an empty Hash |
| | An entry without a list of texts in `permissions` | raises, for the whole call |
| | The reply is not an object, or has an object twice | raises |
| `get_authorized_users` | `{"resource": ..., "tenant": ..., "users": {...}}`, with a list of assignments for each user | the users who have an assignment |
| | `"users": {}` | no users |
| | A field is missing, or an assignment has no user, tenant, resource or role | raises, for the whole call |
| `auth_zen.evaluation` | `{"decision": true}` or `{"decision": false}`, with any other fields | an object whose `allowed?` is the decision |
| | `decision` is missing, or is not `true` or `false` | raises |
| `auth_zen.evaluations` | `{"evaluations": [...]}` with one decision for each question | one object for each question, in the same order |
| | More or fewer decisions than questions, or one that `evaluation` would not accept | raises, for the whole call |
| | No questions | an empty Array, and no request |
| `auth_zen.search_subjects`, `search_resources`, `search_actions` | `{"results": [...], "page": {...}}` | the results of every page |
| | A result whose type or ID is missing or blank, a resource type with a colon, or an action without its name | raises, for the whole call |
| | `next_token` is one that an earlier page had | raises |
| Every call | An empty body, HTML, cut JSON, `null`, or text after the JSON | raises |

An invalid reply raises `Permit::UnexpectedResponseError`.

## Decisions in Ruby code

| Code | Outcome |
| --- | --- |
| `if permit.check(...)` | Runs only if the PDP allows it, because `check` returns `true` or `false` |
| `if permit.auth_zen.evaluation(...).allowed?` | Runs only if the PDP allows it |
| `if permit.auth_zen.evaluation(...)` | **Always runs, also if the PDP denies it** |
| `if permit.auth_zen.evaluations(...).all?(&:allowed?)` | Runs only if the PDP allows all, or if there are no questions |
| `if permit.auth_zen.evaluations(...).all?` | **Always runs, also if the PDP denies all** |

`all?` is `true` for an empty Array, as everywhere in Ruby. This also holds for
`permit.bulk_check([]).all?`. If your list can be empty, decide what that means first.

## Other statuses

| Status | Outcome | Sent again first |
| --- | --- | --- |
| 300 to 399 | `Permit::UnexpectedResponseError`. No redirect is followed. | no |
| 401 | `Permit::UnauthorizedError` | no |
| 403 | `Permit::ForbiddenError`. The PDP has another API key than the client. | no |
| 404 with an empty body, 405 or 501, from `check_in_all_tenants`, `check_url` or `get_local_role_assignments` | The error of the status. Its message says that only the PDP container serves the call, and for `check_in_all_tenants` that `get_user_permissions` works on the cloud PDP. | no |
| Any other 404 | `Permit::NotFoundError` | no |
| 422 | `Permit::ValidationError` | no |
| 429 | `Permit::RateLimitedError` | yes |
| 500, 502, 503, 504 | `Permit::ServerError` | yes |
| Any other status | `Permit::ApiError`, or `Permit::ServerError` from 500 | no |
| No reply | `Permit::ConnectionError` | yes |
| No complete reply in time | `Permit::TimeoutError` | |

A decision changes nothing, so its POST is safe to send again. All attempts share the time limit of
the call.

## Requests

| Input | Outcome |
| --- | --- |
| A name in a Hash that is no field, such as `tenants:` in a resource | `ArgumentError` with the names of the fields. It must not become a check in the default tenant. |
| The same name as a String and as a Symbol | `ArgumentError` |
| A `nil` that was given, also as `key:` or `tenant:` | `ArgumentError`. Only `first_name`, `last_name` and `email` of a user can be `nil`, and are then left out. |
| A blank key, action, tenant or URL | `ArgumentError` |
| An Integer as a key | `ArgumentError`. Use `id.to_s`. |
| `nil` or an empty Array for `tenants:`, `resources:` or `resource_types:` | `ArgumentError`, because leaving it out asks for everything |

In all these cases nothing is sent. An empty resource key would otherwise turn a check of one object
into a check of its whole type.

- **Environment.** The PDP decides with the data of the environment that its own API key belongs to.
  `with_scope` does not change where a decision comes from.
- **Keys** are sent unchanged in the JSON body. A Symbol counts as its text.
- **Text** that is not valid UTF-8 raises `ArgumentError`, in keys, attributes and contexts.
- **Numbers** are sent with all their digits. Send an ID of more than 18 digits as text.
- **Tenant.** A resource without a tenant is checked in the default tenant of the client. The tenant
  is also sent as `tenant` in the context of the resource, unless that context has one of its own.
  `check_in_all_tenants` does not add it there: the PDP puts each tenant only in the tenant field of
  the resource, so the copy would name another one.
  The PDP counts the roles that the user has in the tenant of the request, and does not compare it
  with the tenant of the stored object. Take the tenant from your own data, not from the request of a
  user. `check_in_all_tenants` can return a tenant that the object is not in, for the same reason.
  With `default_tenant: nil`, a resource without a tenant raises `ArgumentError` in `check`,
  `bulk_check`, `filter_objects` and `get_authorized_users`, before anything is sent. One such
  resource refuses a whole `bulk_check` or `filter_objects`. The client does not send the call
  without a tenant, because the cloud PDP decides such a check in the tenant `default`, so it could
  still allow a check whose tenant was forgotten. A `tenant` in a context does not count as the
  tenant of the resource. `check_in_all_tenants` needs no tenant, and then sends none.
  The AuthZEN calls do not add the default tenant. Name it with `tenant:` of the resource, which is
  sent as the property `tenant`. For an evaluation without it, the PDP container ignores the roles
  that the subject has in a tenant, and can ignore those on the object too. The cloud PDP decides in
  the tenant `default`. A property called `tenant` raises `ArgumentError`. The PDP would take it for
  the tenant, so whoever may change a stored attribute of that name could choose the tenant.
- **Attributes** that a call sends count for that call only. In the PDP container, they win over the
  stored attributes of the same name, and over those that your own policy code sets. Two Hashes under
  one name are merged at every depth: a name that the call leaves out keeps its stored value, and an
  empty Hash changes nothing. Any other value, also an Array or `nil`, replaces the stored one as a
  whole.
  A resource from `search_resources` has the stored attributes of the time of the search, and an
  evaluation sends them. Use `found.with(tenant: 'acme', properties: {})`, and the PDP container
  reads the current ones.
- **Context.** Every call sends the context of the client, merged with that of the call. In
  `bulk_check`, each check has its own. The call wins for a name that both have, and two Hashes under
  one name are merged in the same way.
- **Empty Hashes and values that are not set** are left out. The PDP refuses a null in their place.
- **`X-Tenant-ID`** is sent with `check` and `check_url`, so that a proxy can choose between PDPs that
  hold different tenants. The PDP does not read it. A key that a header cannot hold, such as one with
  a space or a letter outside ASCII, is left out of the header, and is still in the body.

## What the PDP leaves out

- A container that has not loaded its policy yet answers `check_url` with `false`, and
  `check_in_all_tenants` and `get_user_tenants` with an empty list, all with status 200. The SDK
  cannot tell that from a real answer. `check` raises then, because the container answers it with
  status 500.
- `check_url` checks the resource type of the URL rule. The parts of the URL are attributes, not the
  key of an object, so roles on one object do not count. The PDP also denies a URL that has two
  values for a query parameter that the rule reads.
- `get_user_tenants` has no tenant in which the user is a member without a role.
- `get_user_permissions` has the permissions from attribute-based rules only if the context has
  `enable_abac_user_permissions` set to `true`, and only for the resource types of the query. Name
  `__tenant` there too, to keep what the roles in tenants allow.
- `tenants:` of `get_user_permissions` narrows the result, and is not a permission check. Before you
  use an entry for one tenant, compare the key of its tenant with the key of that tenant.
- `get_authorized_users` and `search_subjects` have a user whom only an attribute-based rule allows
  only if the context has `enable_abac_authorized_users` set to `true`.
- In `get_user_permissions`, `get_authorized_users` and the AuthZEN searches of the PDP container,
  attribute-based rules are decided without the context of the call. If your own policy code makes an
  attribute from the context, a rule on that attribute can decide otherwise there than in `check`.
- `search_subjects` finds nobody for a resource without a tenant.
- `search_resources` does not look at the action. It finds the objects on which the subject has any
  role, so it is not a decision. It leaves out what a role in the tenant allows, as does
  `search_actions`. A result does not name the tenant of the object. Name it with
  `found.with(tenant: 'acme')` before an evaluation. The properties of a result are the stored
  attributes of the object. The client leaves out one that is called `tenant`, because an evaluation
  would take it for the tenant.
- `search_actions` for a whole type has each action that the subject may do on at least one object of
  the type. The PDP container can find nothing for a resource with a tenant.
- The cloud PDP does not evaluate attribute-based rules, and does not say so.
