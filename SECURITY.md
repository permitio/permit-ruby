# Security policy

## Report privately

Use GitHub's [Report a vulnerability][report] form for issues with `permit-sdk`.
If that option is unavailable, email [support@permit.io](mailto:support@permit.io)
to arrange a private report. Keep details out of public issues and pull requests.

Include the gem version, Ruby version, PDP deployment type, affected method, a minimal
reproduction with synthetic data, and the expected and observed outcomes. Remove API keys,
tokens, headers, session details and customer identifiers from every log and example.

## Supported versions and disclosure

Security fixes target the latest stable minor series on [RubyGems][gem]. Please indicate
whether the issue also occurs on the newest published version if you use an older version.

Maintainers investigate reports privately. Once they confirm a vulnerability, they coordinate
disclosure with the reporter and publish a GitHub security advisory alongside the fixed gem.
Please keep the report private until the fix and advisory are available.

[report]: https://github.com/permitio/permit-ruby/security/advisories/new
[gem]: https://rubygems.org/gems/permit-sdk
