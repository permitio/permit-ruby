# API reference of the Permit.io Ruby SDK

The [site of the SDK][site] describes every public class and method in the newest version of the gem
`permit-sdk`. For the installation, the first permission check and the settings, start with the
[README](../README.md). Then these classes have the most:

| Class or module | What it has |
| --- | --- |
| [`Permit::Client`](https://permitio.github.io/permit-ruby/Permit/Client.html) | The settings, and a method for each service |
| [`Permit::Checks`](https://permitio.github.io/permit-ruby/Permit/Checks.html) | The permission checks, which every client has |
| [`Permit::Services`](https://permitio.github.io/permit-ruby/Permit/Services.html) | The services, such as `Permit::Services::Users` for `permit.users` |
| [`Permit::Models`](https://permitio.github.io/permit-ruby/Permit/Models.html) | The objects that the calls take and return |
| [`Permit::Page`](https://permitio.github.io/permit-ruby/Permit/Page.html), [`Permit::Pages`](https://permitio.github.io/permit-ruby/Permit/Pages.html) | The results of `list` and `all` |
| [`Permit::Error`](https://permitio.github.io/permit-ruby/Permit/Error.html) | The errors of failed calls |

More to read:

- [Decisions](decisions.md): how the client reads each reply of the PDP
- [The HTTP client](http-client.md): time limits, repeats, connections, proxies and certificates
- [Examples](../examples): a short program for each service
- [Migration guide](../MIGRATION.md): how to move to version 1.0.0

[site]: https://permitio.github.io/permit-ruby/
