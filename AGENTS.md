# Permit.io Ruby SDK

Read [Contributing](CONTRIBUTING.md) for prerequisites and publishing. The gem is named
`permit-sdk`. Its client is `Permit`, loaded by `require 'permit'`.

## Setup and checks

```sh
bundle config set --local path vendor/bundle
BUNDLE_FROZEN=true bundle install
pnpm --dir .github/scripts audit --audit-level=low
pnpm --dir .github/scripts install --frozen-lockfile --ignore-scripts
.github/scripts/node_modules/.bin/prek install
bundle exec rubocop
bundle exec rspec
bundle exec bundle-audit check --update
gem build --strict permit-sdk.gemspec
pnpm --dir .github/scripts run check
pnpm --dir .github/scripts run test
.github/scripts/node_modules/.bin/prek run --all-files
```

## Rules

- Keep hand-written client changes in `lib/permit.rb`, `lib/permit/config.rb` and `lib/permit/api/`.
  Avoid unrelated edits to generated files in `lib/openapi_client/` and `docs/`.
- Add RSpec examples in `spec/`. Use loopback or simulated transports and synthetic credentials.
  Exercise denied, malformed, failed and successful responses.
- Never turn a failed permission check into an allow. Keep clients' credentials isolated.
  Avoid logging authorization headers, user input or session data.
- Match the Ruby floor in the gemspec. Preserve Bundler checksums and use the locked tools.
- Test notification changes offline. Keep webhook values and generated previews out of Git.
- Leave releases and registry configuration to maintainers.
