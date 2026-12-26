# The HTTP client

The SDK sends its requests with `Net::HTTP`, which is a part of Ruby. So it adds no HTTP library to
your application.

## What the SDK adds

- **One time limit for the whole call.** `Net::HTTP` limits each read, so a server that sends one
  byte at a time could keep a call open for a long time. The SDK ends the call when its time is up,
  also in the middle of a reply.
- **One request for each attempt.** `Net::HTTP` can send some requests again by itself. The SDK
  turns that off and has its own rule for each operation.
- **Only complete replies.** If a connection ends inside the headers, or before the body is as long
  as the server said, the connection counts as lost.
- **A limit of 64 MiB for a successful reply.** A longer one raises
  `Permit::UnexpectedResponseError`. The SDK reads a reply completely before it returns, which can
  need several times its size in memory. Read long lists in pages. The status and the headers of any
  reply from the API or the PDP can have 1 MiB, and on Ruby 4.1 or later a single header 64 KiB.
  With more, the connection counts as lost.
- **No redirects.** A redirect raises `Permit::UnexpectedResponseError`, so the API key goes only to
  the URL in your settings.
- **No compression**, so the limit counts the bytes that your application gets.

All requests use HTTP/1.1.

## Time limits

`timeout` counts for the whole call: finding the project and the environment of the API key, all
attempts, the waits between them and the body of the reply. When it is over, the call raises
`Permit::TimeoutError`.

There is no other limit for opening a connection. If an address does not answer at all, the first
attempt can use the whole time, and the request is not sent again.

You can also end a call from outside, with `Timeout.timeout`, `Thread#raise` or `Thread#kill`. The
SDK then closes the connection of that call, so that the next call cannot get its reply. Only if a
proxy did not open its tunnel yet, Ruby closes the socket when it collects garbage. The SDK's own
limit is better, because it always closes the socket at once and its error names the operation:

```ruby
permit.with_timeout(0.5).check('jane', 'read', 'document')
```

If you use `Timeout.timeout`, give it no error class. With a class that is a `StandardError`, its
error can come while your logger writes a line. The SDK then takes it for an error of the logger, and
goes on without your limit. The SDK also takes an `ArgumentError` and the errors of a network, such
as `Net::ReadTimeout`, `IOError` and `Errno::ETIMEDOUT`, for a lost connection. So these don't end
the call, and the request can be sent again. All of this is the same for `Thread#raise`.

The SDK is not tested with a fiber scheduler.

## Sending a request again

The client sends a request again only if that is safe for the operation:

| Operation | Sent again after |
| --- | --- |
| Reads, checks, deletes, and others that can be done twice, such as assigning a role | Status 429, 500, 502, 503 and 504, and a lost connection |
| Most calls that create or update something | Status 429, because the server did not start the work |
| `users.sync` | As the first row, and status 409 |
| `api_keys.rotate_secret` | Never |

- After a status from 500, or a connection that was lost during a request, the server may have done
  the work. So the operations of the first row are then also sent again after status 409, and a
  delete of one object that finds nothing succeeds.
- `max_retries` is the number of further requests. The default is 3, and 0 turns them off.
- The client waits as long as a `Retry-After` header asks. If that is more than a minute, or more
  than the time that is left, the call raises the error at once.
- Without that header, the wait is random: up to 0.2 seconds before the first repeat, and up to
  twice as long before each further one, but never more than `max_backoff`.
- A lost connection does not say whether the server did the work. If a call that is not repeated
  raises `Permit::ConnectionError`, look whether the object exists before you create it again.

## Connections

The Permit API and the PDP have separate connections. Each running request has a connection of its
own, so there are as many as there are calls at the same time. Afterwards a connection stays open
for the next call. After about 30 seconds without one, the client does not use it again.

A connection is used again only if its last reply was complete and nothing came after it. In all
other cases the client closes it and opens another.

One client works for all threads. It also works in a process that was made with `fork`, such as a
worker of Puma: the new process opens its own connections and leaves those of the first one alone.

`close` ends the idle connections at once. A request that is already on its way still gets its
reply, and then its connection is closed. A wait before a repeat ends at once, and so does the wait
of a call for another one that asks for the project and the environment of the API key.

A client from `with_scope` or `with_timeout` belongs to the client from `Permit::Client.new`, and
uses its connections:

| Closed | Its own calls | Calls of the clients that came from it | Connections |
| --- | --- | --- | --- |
| The client from `new` | End | End | Closed |
| One from `with_scope` or `with_timeout` | End | Go on | Stay open |

If a host name has several addresses and nothing accepts connections at the first one, Ruby tries
the others.

## Proxies

For an `https` URL, the client uses the proxy in the environment variable `https_proxy` or
`HTTPS_PROXY`, except for the hosts in `no_proxy`. The user and the password can be in the URL of the
proxy, with special characters percent-encoded: `http://user:p%40ss@proxy.example:3128`. The proxy's
own URL has to be an `http` URL.

An `http` URL never uses a proxy, because the proxy would read the API key. With an `https` URL the
proxy never gets the key.

The client always connects directly to this machine: `localhost`, `*.localhost`, `127.0.0.0/8` and
`::1`.

There is no setting for a proxy in the client.

## TLS

The client always checks the certificate of the server and its name. There is no switch that turns
this off. If an authority of your own signed the certificate of your PDP, give the client a PEM file
with `ca_file`.

The file takes the place of the certificates of the system, for the Permit API too. So it needs your
own authority and the public ones. On Debian and Ubuntu, this makes such a file:

```sh
cat /etc/ssl/certs/ca-certificates.crt company-ca.pem > certificates.pem
```

TLS 1.2 is the oldest version that the client speaks. The rest follows the OpenSSL of the system:
with OpenSSL 3.5 or later, that includes the hybrid key exchange X25519MLKEM768.

## Tests of your application

Tools that replace `Net::HTTP`, such as WebMock, also catch the requests of the SDK.
