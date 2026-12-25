# Security policy

## Report a vulnerability privately

Use [Report a vulnerability][report] in the **Security** tab of the repository. If the form is
unavailable, write to <support@permit.io>. Keep the details out of public issues and pull requests.

Include the versions of `permit-sdk` and `json` from your `Gemfile.lock`, the versions of Ruby and
OpenSSL (`ruby -ropenssl -e 'puts RUBY_VERSION, OpenSSL::OPENSSL_LIBRARY_VERSION'`), the methods
that you call, what you expected and what happened, and the shortest code that shows it. Use
synthetic users, resources and tenants. Remove API keys, authorization headers, whole replies,
customer data and private host names from logs.

If a credential was exposed, contact its owner at once, so that it can be revoked and replaced. The
report needs the file, the line and the commit, and never the credential.

## Supported versions and disclosure

| Version | Security fixes |
| --- | --- |
| 1.x | Yes, in a new version |
| 0.0.4 and earlier, and commits from before 1.0.0 | No. The [migration guide](MIGRATION.md) describes the move to 1.x. |

The maintainers answer a report within 7 days. They confirm the impact privately, and release a fix
or publish an advisory within 90 days of the report. They agree on the date of the disclosure with
you. Keep the details private until then.

## Verify a gem

From 1.0.0 on, the workflow that builds a gem also signs it. The signature has the repository, the
commit and the workflow. With the [GitHub CLI](https://cli.github.com) you can check it:

```sh
gem fetch permit-sdk --version 1.0.0
gh attestation verify permit-sdk-1.0.0.gem --repo permitio/permit-ruby \
  --signer-workflow permitio/permit-ruby/.github/workflows/release.yaml
```

A second signature is for the list of what the gem needs at run time, in the CycloneDX format. Add
`--predicate-type https://cyclonedx.org/bom` to check it.

Commit `Gemfile.lock` in your application, with checksums. `bundle lock --add-checksums` adds them,
and each `bundle install` then takes only the same gem.

## Protect the client

- Keep API keys on the server, and use a separate environment of Permit for tests.
- Use `https:` for a PDP or an API that is not on the same machine. If it has a certificate of your
  own authority, use `ca_file`. See [TLS](docs/http-client.md#tls).
- Take the user and the tenant from the session that your application authenticated.
- A call that fails raises. Deny access if a check raises, and never treat the error as a decision.
- The cloud PDP does not evaluate attribute-based rules, and its reply does not say so. Use the PDP
  container if your policy has such rules.

[report]: https://github.com/permitio/permit-ruby/security/advisories/new
