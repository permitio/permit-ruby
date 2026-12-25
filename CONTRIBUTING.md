# Contributing to the Permit.io Ruby SDK

Open a pull request against `main`. Describe the change, what it means for an application that uses
the SDK, and how you tested it. Add a test for each fix. Follow the [code of
conduct](CODE_OF_CONDUCT.md), and report vulnerabilities [privately](SECURITY.md).

## Set up a checkout

You need:

- The Ruby version in [.ruby-version](.ruby-version), and a C compiler for the gems with extensions
- Python 3.11 or later for the [spec kit](api-specs/README.md) and the specs that use it
- Git, Bash and `jq`
- Node.js and pnpm in the versions of [package.json](package.json), only for the workflow scripts in
  [.github/scripts](.github/scripts/) and for the Git hooks

Run these commands from the root of the repository. Bundler installs the version of itself that
[Gemfile.lock](Gemfile.lock) names.

```sh
bundle config set --local path vendor/bundle
bundle install
pnpm install --frozen-lockfile --ignore-scripts
pnpm exec prek install
```

## Check a change

```sh
bundle exec rspec spec/services/users_spec.rb
bundle exec rubocop
bundle exec rake types
bundle exec rake
pnpm exec prek run --all-files
```

`bundle exec rake` runs the style check, the types, the spec kit, all specs and the API reference.
`COVERAGE=1 bundle exec rspec` measures the coverage: the specs have to cover 95% of the lines and
90% of the branches of the code that is not generated.

The specs need no API key and no network, because a server on your machine answers them. Never print
an API key, a whole reply or an error that is not cleaned, and use synthetic users in specs.

| Folder | Contents |
| --- | --- |
| `lib`, `sig` | The SDK and its RBS types. Everything in `Permit::Internal` can change in any version. |
| `lib/permit/generated`, `sig/permit/generated` | Written by `python3 api-specs/kit.py models`. Do not edit them. |
| `api-specs` | The pinned API specs, the list of operations, and the wire cases that other SDKs have too |
| `spec` | The specs. `spec/conformance_spec.rb` plays the wire cases against the SDK. |
| `examples` | One small program for each service |
| `docs` | Guides |

- To add a method for an operation of the API, follow [Add an API
  operation](docs/adding-operations.md).
- A change of the public API changes `api.txt`. Run `bundle exec ruby scripts/api_snapshot.rb >
  api.txt` after an intended one, and review the difference. Within a major version, a public name,
  a type and the name of a parameter stay as they are.
- A new file outside `lib` and `sig` stays out of the gem. `spec/package_spec.rb` says which files
  are in it, builds it, and uses it in an empty folder.

`CI` runs the specs on Ruby 3.3, 3.4, 4.0 and 4.1, with the lowest and the highest version of
`json`, and once on Debian. It fails for a warning of Ruby, and for an example that was left out.
The first failure stops the whole run, so the log of the job that failed has the reason.
One job also compares each result with its type in `sig` while the specs run:

```sh
bundle exec ruby -r ./.github/scripts/return_types.rb -S rspec --tag '~unhooked'
```

Give the tag `:unhooked` to an example that cannot work with these checks, such as one that reads
the parameters of a method or has a short time limit.

## Dependencies

The gem needs `json` and nothing else at run time, and a spec keeps it so. Commit the lockfiles with
a change of the development tools, and keep the checksums. A new version of a tool has to be at
least seven days old. A weekly scan checks the lockfiles, the versions that an application can get,
and the Git history.

Dependabot opens pull requests for Bundler, npm, GitHub Actions and the Git hooks. It does not know
these versions, so update them by hand:

- the Ruby versions in [ci.yml](.github/workflows/ci.yml),
  [release.yaml](.github/workflows/release.yaml) and [.ruby-version](.ruby-version)
- the image of the job `debian` in [ci.yml](.github/workflows/ci.yml), with its digest
- Gitleaks in [install-gitleaks.sh](.github/scripts/install-gitleaks.sh), and Trivy and zizmor in
  the workflows

## Workflows

The rule for `main` requires the check `CI` alone, which waits for every other job of its workflow.
Each Monday, `security.yml` scans the dependencies and the history, and `spec-drift.yml` compares
the published API specs with the pinned ones. Run the checks of the workflow scripts with:

```sh
pnpm run check
pnpm run test
```

The workflows post to Slack with the shared action `slack-notify` of
[permitio/actions](https://github.com/permitio/actions). The `config` of the step says what the
message reports. With `dry-run: true` the action posts nothing and has the message in its output
`payload`. Do not print the message of the security scan in a public log.

A merge into `main` publishes nothing. See [Publishing](PUBLISHING.md) for the maintainers' steps.
