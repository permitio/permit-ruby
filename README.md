# Permit.io Ruby SDK

Check what a user can do before your Ruby service reads or changes a resource. The
`permit-sdk` gem asks a Policy Decision Point (PDP) for permission and uses the Permit API
to sync users and look up resources and tenants.

[![Gem version][gem-badge]][gem] · [CI][ci] · [API reference](docs/README.md) ·
[Changelog](CHANGELOG.md)

![Permit.io Ruby SDK](imgs/Ruby.png)

## Try the SDK locally

This guide targets the source checkout. The [published 0.0.4 gem][v004] predates these
dependency and loading fixes. On case-sensitive filesystems that gem can fail to load
`Logger`. To try the updated SDK now, use a checkout with Ruby 3.3.14 or later and Bundler.

```sh
git clone https://github.com/permitio/permit-ruby.git
cd permit-ruby
bundle config set --local path vendor/bundle
BUNDLE_FROZEN=true bundle install
bundle exec ruby -rpermit -e 'puts Permit::DEFAULT_PDP_URL'
bundle exec rspec
```

The first command after installation prints `http://localhost:7766`. The tests use local
fixtures and need no Permit credentials. To use the checkout in a neighboring application,
put `gem 'permit-sdk', path: '../permit-ruby'` in its Gemfile and run `bundle install`.

## Check a permission

Set `PERMIT_API_KEY` in your server's environment. Run a PDP for the same Permit environment
on port 7766, or set `PERMIT_PDP_URL` to a trusted PDP. Use HTTPS for remote connections.
Keep the API key on the server and out of logs and source control.

Save the following as `check.rb`. Use a user key, action and resource from your own policy.

```ruby
require 'permit'

permit = Permit.new(
  ENV.fetch('PERMIT_API_KEY'),
  ENV.fetch('PERMIT_PDP_URL', Permit::DEFAULT_PDP_URL)
)

document = { type: 'document', key: 'quarterly-report', tenant: 'acme' }
allowed = permit.check('alex', 'read', document)

puts allowed ? 'Allowed' : 'Denied'
```

```sh
bundle exec ruby check.rb
```

The result depends on the policy for `alex` in tenant `acme`. Only an explicit allow
decision should authorize the operation. A network failure, non-200 response or malformed
JSON can raise an exception. Keep the operation blocked if the PDP is unavailable.

For the default tenant, `permit.check('alex', 'read', 'document:quarterly-report')`
uses the same resource type and key. A fourth argument can supply additional decision context.

## Sync a user

The following call writes to the Permit API. Use a test environment and the client created
above. Supply a stable user key and the fields you want to create or update.

```ruby
permit.sync_user({ key: 'alex', first_name: 'Alex', email: 'alex@example.com' })
```

Syncing user details does not assign roles. Use the same key in subsequent permission checks.

| Task | SDK call |
| --- | --- |
| Look up a user | `permit.api.users.get('alex')` |
| Look up a tenant | `permit.api.tenants.get('acme')` |
| Look up a resource type | `permit.api.resources.get('document')` |
| Create an Elements session | `permit.elements.login_as(user_id, tenant_id)` |

Call `login_as` only after authenticating the user and verifying their tenant membership.
Treat the returned session as a credential.

## More resources

- [API reference and models](docs/README.md)
- [Migration notes for 0.0.4 users](MIGRATION.md)
- [Development, tests and publishing](CONTRIBUTING.md)
- [Security reporting](SECURITY.md) and [code of conduct](CODE_OF_CONDUCT.md)
- [Apache License 2.0](LICENSE)

[gem]: https://rubygems.org/gems/permit-sdk
[gem-badge]: https://img.shields.io/gem/v/permit-sdk
[v004]: https://rubygems.org/gems/permit-sdk/versions/0.0.4
[ci]: https://github.com/permitio/permit-ruby/actions/workflows/ci.yml
