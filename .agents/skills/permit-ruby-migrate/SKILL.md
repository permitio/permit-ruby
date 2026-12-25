---
name: permit-ruby-migrate
description: Upgrade a Ruby application to the Permit SDK 1.0, from the gem permit-sdk 0.0.4, from an earlier commit of permitio/permit-ruby, or from an OpenapiClient that was generated for Permit.
---

# Upgrade a Permit Ruby application

Read the [migration guide][guide]. Apply the entries that concern the application, and report the
results with their IDs.

## Every upgrade

1. Find where the `Gemfile`, the `Gemfile.lock` and each `gemspec` name the SDK, and run the tests
   of the application before you change anything. Do not downgrade.
2. Change the code as described below.
3. Run the tests with fake replies. Review the changes of `Gemfile.lock`. Never use live Permit
   credentials or write to a real environment.
4. Report each ID that you applied, each place that needs a decision of the owner, and what you did
   not test.

## To 1.0

1. Check that the application runs on Ruby 3.3 or later, also where it is built and tested.
2. Find every call to Permit: search for `Permit`, `OpenapiClient`, `permit-sdk`, `api.permit.io`,
   `cloudpdp`, `7766` and `/allowed`. An application can list the gem and still send its own HTTP
   requests.
3. Still on the old code, make sure that a test covers each of these calls: what it sends, the
   result, and what happens if the call fails. Add those that are missing. Ruby reports a wrong name
   only when the line runs, so a call without a test can hide a mistake.
4. RUBY-1-05, RUBY-1-06 and RUBY-1-07 concern every application. Look at the environment variables
   where the application runs, at the time limits and the repeats, and at the log.
5. Before you change the gem, search for the changes that Ruby does not report:

   | Search for | Entry |
   | --- | --- |
   | `rescue RuntimeError`, `rescue OpenapiClient::ApiError`, `Errno::`, `SocketError`, `Net::` and `JSON::ParserError` around calls to Permit | RUBY-1-01 |
   | `rescue => e`, `rescue StandardError` and a `rescue` at the end of a line around a check | RUBY-1-01 |
   | `.code`, `response_body`, `response_headers` and `message` of a failed call, and tests that compare a message | RUBY-1-01 |
   | A fake PDP in tests, and a proxy or a gateway in front of the PDP | RUBY-1-02 |
   | `.check(` with a resource that names no `tenant`, and policy code that reads `resource.context.tenant` | RUBY-1-03 |
   | `.check(` with a resource that is a text without a colon, or one built from an ID that can be empty | RUBY-1-04 |
   | `Permit.new(`, and `ENV` with a name that starts with `PERMIT_` or has `PDP` in it | RUBY-1-05 |
   | `timeout`, and code or jobs that repeat a failed call, such as `retry`, `retry_on` and `sidekiq_retry_in` | RUBY-1-06 |
   | `debug`, `debugging` and a logger that the client gets | RUBY-1-07 |
   | `=> nil`, `: nil` and variables that can be `nil` in a call that creates, updates or lists | RUBY-1-08 |
   | `list_` followed by `empty?`, `blank?`, `present?`, `size`, `length`, `[`, `== []` or `if`, and lists without `per_page` | RUBY-1-09 |
   | `.data` and `page:` | RUBY-1-09 |
   | `list_role_assignments` | RUBY-1-10 |
   | `sync_user` and `replace_user` with a use of the result | RUBY-1-11 |
   | `404` after a delete or an unassign, and jobs that try a removal again | RUBY-1-12 |
   | `http_proxy`, `https_proxy` and `no_proxy`, also in capital letters, and a PDP behind a redirect | RUBY-1-13 |
   | `redirect_url`, `token` and `secret` of a reply | RUBY-1-14 |
   | `to_s`, `inspect`, `puts`, `to_json`, `render json:` and `to_hash` with a model, and logs and tests that have its text | RUBY-1-14 |
   | `attributes[:`, `attributes.dig(`, `attributes.fetch(`, `context[:` and other reads of free-form data with a Symbol | RUBY-1-15 |
   | `object_id`, also as `&:object_id`, of a relationship tuple | RUBY-1-16 |
   | `attributes:` and the context of a check, with a `Time`, a `Date`, a `BigDecimal` or the values of a database record | RUBY-1-17 |

6. Change the gem with RUBY-1-20, and then all calls of the old gem in the same step:
   - the client: RUBY-1-21
   - permission checks: RUBY-1-22. The fourth argument of `.check(` becomes `context:`.
   - `permit.api.`, `sync_user` and `login_as(`: RUBY-1-23. It also says which keys a call refuses,
     such as an Integer.
   - `OpenapiClient::`: RUBY-1-24 and RUBY-1-25. Take the project and the environment out of each
     call when you change its name.
   - calls that 1.0 does not have: RUBY-1-26. Ask the owner before you remove what they did.
   - stubs of Typhoeus and of old classes: RUBY-1-27

   A client that the owner generated and keeps in the application can move later, one call at a
   time.
7. A model with a wrong name of a field raises only when the line runs. Run each changed line in a
   test. If the project has a type checker for RBS, such as Steep, run it too.
8. Test a user who is allowed, a user who is denied, and a PDP that can't be reached. The last one
   must not give access. Create the client of the tests with `max_retries: 0`, so that they do not
   wait for repeats. If the application only manages users, roles or other data, test each call with
   a failure instead.
9. Search again for `Permit.new(`, `OpenapiClient` and `typhoeus`. Remove the gem `typhoeus` only if
   nothing else in the application uses it.

[guide]: https://github.com/permitio/permit-ruby/blob/main/MIGRATION.md
