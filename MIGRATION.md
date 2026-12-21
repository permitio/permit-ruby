# Moving from permit-sdk 0.0.4 to the source checkout

The checkout contains changes that are absent from [the 0.0.4 distribution][gem].
Use the [local setup](README.md#try-the-sdk-locally) to try them without publishing a gem.

## R1. Check your Ruby runtime

Use Ruby 3.3.14 or newer. Update the application lockfile against the local gem and test
the resolved runtime dependencies. The gem now declares its runtime dependencies and loads
the standard library's lowercase `logger` feature. Both `require 'permit'` and
`require 'permit-sdk'` load the client in this checkout.

## R2. Review permission decisions

`Permit#check` grants access only when the PDP returns the JSON boolean `true` in `allow`.
Check fixtures for truthy strings or numbers and test a missing decision, a denial and
a transport failure. Avoid granting access in exception handlers.

## R3. Configure each instance

The public constructor remains `Permit.new(token, pdp_url, api_url, debug, logger)`.
Each client uses its own API configuration. If an application previously set
`OpenapiClient.configure` globally, pass its endpoint and key to each `Permit` instance.
Use `permit.api.client` for lower-level API classes as in [the reference](docs/README.md).

## R4. Replace internal helpers

Applications using only the public constructor need no changes here. If you instantiate
`PermitConfig` directly, pass `debug:` and `logger:` as keywords. The internal
`Utils.get_schema_from_url` and `Utils.get_host_from_url` helpers have been removed.
Use the standard URI parser. The authority includes a nondefault port.

```ruby
require 'uri'

uri = URI.parse('https://example.com:8443')
scheme = uri.scheme
authority = uri.authority
```

[gem]: https://rubygems.org/gems/permit-sdk/versions/0.0.4
