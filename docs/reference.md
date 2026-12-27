# API reference of the Permit.io Ruby SDK

This site describes every public class and method in the newest version of the gem `permit-sdk`. For
the installation, the first permission check and the settings, start with the [README][readme].

| Class or module | What it has |
| --- | --- |
| [`Permit::Client`](https://permitio.github.io/permit-ruby/Permit/Client.html) | The settings, and a method for each service |
| [`Permit::Checks`](https://permitio.github.io/permit-ruby/Permit/Checks.html) | The permission checks, which every client has |
| [`Permit::Services`](https://permitio.github.io/permit-ruby/Permit/Services.html) | The services, such as `Permit::Services::Users` for `permit.users` |
| [`Permit::Models`](https://permitio.github.io/permit-ruby/Permit/Models.html) | The objects that the calls take and return |
| [`Permit::Page`](https://permitio.github.io/permit-ruby/Permit/Page.html), [`Permit::Pages`](https://permitio.github.io/permit-ruby/Permit/Pages.html) | The results of `list` and `all` |
| [`Permit::Error`](https://permitio.github.io/permit-ruby/Permit/Error.html) | The errors of failed calls |

More to read in the repository:

- [Decisions][decisions]: how the client reads each reply of the PDP
- [The HTTP client][http]: time limits, repeats, connections, proxies and certificates
- [Examples][examples]: a short program for each service
- [Migration guide][migration]: how to move to version 1.0.0

[decisions]: https://github.com/permitio/permit-ruby/blob/main/docs/decisions.md
[examples]: https://github.com/permitio/permit-ruby/tree/main/examples
[http]: https://github.com/permitio/permit-ruby/blob/main/docs/http-client.md
[migration]: https://github.com/permitio/permit-ruby/blob/main/MIGRATION.md
[readme]: https://github.com/permitio/permit-ruby/blob/main/README.md
