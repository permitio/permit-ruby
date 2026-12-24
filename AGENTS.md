# Permit.io Ruby SDK

Read [Contributing](CONTRIBUTING.md) for prerequisites and publishing. The gem is named
`permit-sdk`. Its client is `Permit`, loaded by `require 'permit'`.

## Setup and checks

```sh
bundle config set --local path vendor/bundle
BUNDLE_FROZEN=true bundle install
pnpm audit --audit-level=low
pnpm install --frozen-lockfile --ignore-scripts
node_modules/.bin/prek install
bundle exec rubocop
bundle exec rspec
bundle exec bundle-audit check --update
gem build --strict permit-sdk.gemspec
pnpm run check
pnpm run test
node_modules/.bin/prek run --all-files
```

## Rules

- Keep hand-written client changes in `lib/permit.rb`, `lib/permit/config.rb` and `lib/permit/api/`.
  Avoid unrelated edits to generated files in `lib/openapi_client/` and `docs/`.
- Add RSpec examples in `spec/`. Use loopback or simulated transports and synthetic credentials.
  Exercise denied, malformed, failed and successful responses.
- Never turn a failed permission check into an allow. Keep clients' credentials isolated.
  Avoid logging authorization headers, user input or session data.
- Match the Ruby floor in the gemspec. Preserve Bundler checksums and use the locked tools.
- Test notification changes with `dry-run: true` of the shared Slack action, without a post to
  Slack. Keep webhook values out of Git.
- Leave releases and registry configuration to maintainers.
