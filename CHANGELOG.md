# Changelog

Every version is on [RubyGems][versions]. From 1.0.0 on, the text of a version is also the text of
its [GitHub release][releases].

## 1.0.0

A new client with a new public API. It replaces the versions 0.0.1 to 0.0.4 and the client that was
in this repository before. The [migration
guide](https://github.com/permitio/permit-ruby/blob/main/MIGRATION.md) describes each change that an
application has to make.

- The gem needs Ruby 3.3 or later, and `json` 2.21.2 or later. It has no other dependency.
- `Permit::Client` is the client. It reads the API key and the addresses from `PERMIT_API_KEY`,
  `PERMIT_PDP_URL` and `PERMIT_API_URL` if you do not pass them. Threads can share one client, and
  it works after a `fork`. `with_scope` and `with_timeout` return other clients on the same
  connections.
- The client has the decisions: `check`, `bulk_check`, `filter_objects`, `check_in_all_tenants`,
  `check_url`, `get_user_tenants`, `get_user_permissions` and `get_authorized_users`.
  `get_local_role_assignments` and `get_all_local_role_assignments` list the role assignments that
  the PDP holds. `auth_zen` has the evaluations, searches and metadata of AuthZEN. See
  [Decisions](https://github.com/permitio/permit-ruby/blob/main/docs/decisions.md).
- 27 more services manage users, tenants, roles, resources, relationships, condition sets, projects,
  environments and the other parts of the Permit API. Each one has an
  [example](https://github.com/permitio/permit-ruby/tree/main/examples).
- A list returns one `Permit::Page`, and `all` reads the pages as a loop needs them. Both have
  `empty?`, which `present?` and `blank?` of Rails use. Models have a reader for each field, and
  `to_h` and `to_json`. An update tells nil from a value that you leave out.
- Every call that fails raises a `Permit::Error`, also when a reply is not what the SDK expects.
  Common statuses have a class of their own, such as `Permit::NotFoundError`. A wrong argument
  raises an `ArgumentError`, and nothing is sent. This includes nil and a blank text as a key or a
  filter.
- Each call has one time limit for all its attempts, 30 seconds by default. The SDK sends a request
  again only where this cannot do the same thing twice. See [the HTTP
  client](https://github.com/permitio/permit-ruby/blob/main/docs/http-client.md).
- `facts_via_pdp: true` sends users, tenants, role assignments, resource instances and relationship
  tuples through the PDP container, and `wait_for_sync` asks it to wait until a change reaches it.
- `inspect`, errors and log lines show no API key and no other credential. `inspect` of a model and
  log lines show no personal data of a user either. `to_h` and `to_json` of a model have it, and the
  message of an error can have it, because it quotes the reply.
- The gem has RBS types for its public API, for Steep and other type checkers.
- Each gem has a signature with the commit and the workflow that built it. [Verify a
  gem](https://github.com/permitio/permit-ruby/blob/main/SECURITY.md#verify-a-gem) says how to check
  it.

## [0.0.4][v004] · 2023-02-07

Added Elements login through `permit.elements.login_as` and updated resource and tenant lookups.

## [0.0.3][v003] · 2023-02-06

Added API URL helpers and updated the installation and usage guide.

## [0.0.2][v002] · 2023-02-06

Updated gem packaging to use the release tag as the published version.

## [0.0.1][v001] · 2023-02-06

Introduced the Ruby client for permission checks and user synchronization.

## [0][v0] · 2023-02-06

An additional early package was uploaded under the version number `0`.

[releases]: https://github.com/permitio/permit-ruby/releases
[versions]: https://rubygems.org/gems/permit-sdk/versions
[v004]: https://rubygems.org/gems/permit-sdk/versions/0.0.4
[v003]: https://rubygems.org/gems/permit-sdk/versions/0.0.3
[v002]: https://rubygems.org/gems/permit-sdk/versions/0.0.2
[v001]: https://rubygems.org/gems/permit-sdk/versions/0.0.1
[v0]: https://rubygems.org/gems/permit-sdk/versions/0
