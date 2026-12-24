# Contributing to the Ruby SDK

Use [issues][issues] to describe a bug or propose a change. Include a minimal reproduction
and your Ruby and gem versions. [Report security issues privately](SECURITY.md) and follow
the [code of conduct](CODE_OF_CONDUCT.md).

## Set up development

Use the Ruby version in [`.ruby-version`](.ruby-version) and the Bundler version under
`BUNDLED WITH` in [Gemfile.lock](Gemfile.lock). Install Git, Bash, jq, Go for the hooks
and libcurl for the API client. Node.js and pnpm are only needed for repository tooling.
Their versions are pinned in [the workflow manifest](package.json).

```sh
bundle config set --local path vendor/bundle
BUNDLE_FROZEN=true bundle install
pnpm audit --audit-level=low
pnpm install --frozen-lockfile --ignore-scripts
node_modules/.bin/prek install
```

## Run the checks

```sh
BUNDLE_FROZEN=true bundle check
bundle exec rubocop
bundle exec rspec
bundle exec bundle-audit check --update
gem build --strict permit-sdk.gemspec
node_modules/.bin/prek run --all-files
```

To run a single example, pass a file and line to `bundle exec rspec`. Use
`bundle exec rubocop -a` to apply safe lint and formatting fixes and review the diff.

The [CI workflow](.github/workflows/ci.yml) checks the locked dependencies and both ends of
the supported direct dependency ranges. It also builds the gem, verifies the packaged files
and imports the installed gem in isolation.

For workflow changes, run the TypeScript checks and tests. The tests make no Slack requests.

```sh
pnpm run check
pnpm run test
```

The workflows post to Slack with the shared action `slack-notify` of
[permitio/actions](https://github.com/permitio/actions). The `config` of the step says what
the message reports. With `dry-run: true` the action posts nothing and has the message in its
output `payload`. Do not print the message of the security scan in a public log.

## Send a pull request

- Branch from `main`. Explain what changes for callers, how to reproduce the old behavior
  and what tests you ran. Include a regression test where possible.
- Put SDK behavior in `lib/permit.rb` and `lib/permit/api/`. Keep generated types under
  `lib/openapi_client/` aligned with the [API reference](docs/README.md).
- Update the gemspec for runtime bounds and the Gemfile for development tools. Refresh
  `Gemfile.lock` with Bundler, preserve its checksums and review the resolved changes.
- Use synthetic users, API keys and test responses. Keep credentials and personal information
  out of changes, logs and screenshots.

## How maintainers publish

Pull requests and merges run tests. Only a published GitHub release can trigger
[the RubyGems workflow](.github/workflows/release.yaml).

1. Before publishing, register a RubyGems trusted publisher for `permit-sdk` using
   `permitio/permit-ruby`, workflow `release.yaml` and the protected `release` environment.
   Require reviewer approval for that environment.
2. In a separate release change, update the gemspec, lockfile and [changelog](CHANGELOG.md)
   together. Choose a new version after checking [RubyGems][versions]. The current source
   version may already exist on the registry.
3. After review and merge into `main`, publish a stable GitHub release tagged `X.Y.Z` or
   `vX.Y.Z`, matching the committed gemspec. Review the validated build before approval.
4. The publishing job verifies the manifest, attests the package and its dependency inventory,
   and requests short-lived RubyGems credentials through OpenID Connect. A separate job verifies
   the attestations and compares the downloaded gem to the tested package.
5. If the workflow fails, check RubyGems and the workflow logs before attempting a retry.
   A failure after upload can leave a published gem.

To inspect an artifact from this workflow, set `GEM_FILE` to the downloaded gem's path.

```sh
gh attestation verify "$GEM_FILE" --repo permitio/permit-ruby
gh attestation verify "$GEM_FILE" --repo permitio/permit-ruby \
  --predicate-type https://cyclonedx.org/bom
```

[issues]: https://github.com/permitio/permit-ruby/issues
[versions]: https://rubygems.org/gems/permit-sdk/versions
