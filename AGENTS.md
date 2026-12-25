# Working on the Permit.io Ruby SDK

The gem is `permit-sdk` and the module is `Permit`. Everything in `Permit::Internal` can change in
any version. [Contributing](CONTRIBUTING.md) has the tools and their versions. Run the checks from
the root of the repository:

```sh
bundle config set --local path vendor/bundle
bundle install
bundle exec rspec spec/services/users_spec.rb
bundle exec rubocop
bundle exec rake types
bundle exec rake doc
pnpm install --frozen-lockfile --ignore-scripts
pnpm run check
pnpm run test
pnpm exec prek run --all-files
```

- The SDK needs Ruby 3.3 and only the gem `json`. Do not use syntax or a method that only a later
  Ruby has.
- A failed call always raises. Never turn a failure or an unclear reply into a decision. See
  [Decisions](docs/decisions.md).
- Follow [Add an API operation](docs/adding-operations.md) to add a method. The [spec
  kit](api-specs/README.md) lists the operations. Other SDKs have the same copy, so change a shared
  file in all of them.
- Never edit `lib/permit/generated` or `sig/permit/generated`. Change the spec kit, run
  `python3 api-specs/kit.py models`, and commit both together.
- Each file in `lib` has its types in `sig`. Steep is strict.
- Within a major version, keep every public name, type and parameter name. After an intended change,
  run `bundle exec ruby scripts/api_snapshot.rb > api.txt` and commit `api.txt`.
- Test calls against the local stub server: allowed and denied decisions, bad bodies and failed
  requests. Use synthetic users. Never log an API key, a whole reply or an error that is not
  cleaned.
- Do not call a real PDP or the Permit API, and do not post to Slack.
- A published GitHub release uploads a gem. Never create a tag or a release, and never approve one,
  without the word of a maintainer. See [Publishing](PUBLISHING.md).
- Commit the lockfiles with a change of the development tools, and keep the checksums.
- To move an application to version 1.0.0, follow [MIGRATION.md](MIGRATION.md).
