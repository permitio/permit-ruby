# Publishing the Ruby SDK

The gem is `permit-sdk` on [RubyGems][versions]. A published GitHub release starts the [release
workflow](.github/workflows/release.yaml). It builds and tests the gem, and uploads it after a
person approved it. A push, a merge and a pull request publish nothing.

RubyGems never accepts a version number twice, also not after the version was withdrawn. GitHub
never accepts the tag of a published release twice. So the fix of a bad version is a new version,
and a [rehearsal](#rehearse-a-release) comes before each release.

## Prepare a release

1. Set the number in `lib/permit/version.rb`, such as `1.1.0`, or `1.1.0.rc1` for a release
   candidate. Run `bundle lock`, because `Gemfile.lock` has the number too.
2. Write the notes in the [changelog](CHANGELOG.md) under a heading with the final number, such as
   `## 1.1.0`. A candidate has the same notes. Use whole addresses for links, because the page of
   the release shows the same text.
3. For a final version, set it in the commands of the [security
   policy](SECURITY.md#verify-a-gem).
4. Merge to `main` and wait until `CI` is green.
5. [Rehearse](#rehearse-a-release) this commit, and then release it.

Release a candidate first, and then the final version in a second pull request that changes only the
number. `gem install` and Bundler take a candidate only if somebody asks for it.

## Rehearse a release

```sh
gh workflow run release.yaml --repo permitio/permit-ruby --ref main
```

This does everything that a release does before the approval, with the number in
`lib/permit/version.rb`. It checks the version, the changelog, `CI`, RubyGems and the settings of
the environment `release`. All tests of the commit ran in `CI`, which has to be green. Then it
builds the gem twice and compares the two, and uses it in an empty folder on a stand-in for the
PDP. It creates nothing, needs no approval and posts nothing to Slack.

A rehearsal cannot try what needs the approval: the signature, the credentials from RubyGems and the
upload. A release candidate tries these.

## Release

An administrator creates the release, because a rule keeps version tags for administrators. The tag
is the number without a `v`. Use the commit that was rehearsed:

```sh
bash .github/scripts/release-notes.sh 1.1.0 > notes.md
gh release create 1.1.0 --repo permitio/permit-ruby --target <full SHA of the commit> \
  --title 1.1.0 --notes-file notes.md
```

For a candidate, use its number in all places, such as `1.1.0.rc1`, and add `--prerelease`.

Then open the run of the workflow, look at the results of the first two jobs, choose **Review
deployments** and approve the environment `release`.

| Job | What it does |
| --- | --- |
| `check` | Checks that the tag, the code and the changelog have the same version, that the commit is on `main` with a green `CI`, that RubyGems does not have the version, and that publishing needs an approval |
| `candidate` | Builds the gem twice, compares the two and uses it in an empty folder |
| Approval | A person allows the upload |
| `publish` | Compares the gem with the tested one, signs it, and uploads it with its signature |
| `verify` | Compares the gem on RubyGems with the tested one, checks its signatures, and uses it in an empty application on Ruby 3.3 and 4.0 |
| `reference` | Publishes the [API reference][reference] of a final version |
| `notify` | Posts the result to Slack |

`publish` uses [trusted publishing][trusted]: RubyGems gives this workflow credentials for some
minutes, so no key is stored. Code from the internet never runs in this job. If a signature cannot
be made, the job stops before the upload.

## If a release fails

Use **Re-run failed jobs** in the same run. GitHub allows it for 30 days. A second run of `publish`
asks for the approval again. If RubyGems has the gem already, it uploads nothing.

| What failed | What to do |
| --- | --- |
| `check` | The log says what is wrong. If `CI` was not green yet or a setting is wrong, repair that and run the failed jobs again. If the commit is wrong, prepare the next number, because the tag is used up. |
| `candidate` | If the cause is not in the commit, such as a lost connection, run the failed jobs again. Otherwise prepare the next number. |
| `publish` | Look at [RubyGems][versions] first, because the upload can have worked. Then run the failed jobs again. If RubyGems refuses the credentials, compare the trusted publisher with step 2 of the [setup](#maintainer-setup). |
| `verify` does not find the version | RubyGems can be slow. Run the failed jobs again. |
| `verify` finds another gem or no signature | Do not announce the version. Find the reason, [withdraw the version](#withdraw-a-bad-version), and release a new one. |
| `reference` | The version is out and good. Run the failed jobs again. |

## Withdraw a bad version

1. Release a fixed version first, with the next number. Applications then have somewhere to go.
2. Name the problem in the notes of the bad version, here and on GitHub. If it is a vulnerability,
   publish a [security advisory][advisories]. `bundle audit` then warns the applications that have
   it, once the Ruby advisory database has the advisory too.
3. If nobody may install the bad version any more, an owner of the gem can take it off RubyGems with
   `gem yank permit-sdk --version 1.1.0`. This breaks `bundle install` for each application that has
   the version in its `Gemfile.lock`. RubyGems allows it only for 30 days, and only up to 100,000
   downloads.

## The API reference

<https://permitio.github.io/permit-ruby/> has the classes and the guides of the newest final
version. `.yardopts` names the guides. The [reference
workflow](.github/workflows/reference.yml) builds the site from the tag that GitHub marks as
"Latest". To publish it again:

```sh
gh workflow run reference.yml --repo permitio/permit-ruby --ref main
```

`bundle exec rake doc` builds the same pages in `doc/`. It fails if YARD warns, if a public name has
no text, or if a link leads nowhere. `CI` runs it too.

## Maintainer setup

These steps are done once, in this order. An administrator of the repository does all of them but
the second one.

1. **Environment `release`.** In **Settings**, **Environments**, `release` needs:
   - Required reviewers: the team of the maintainers. Turn **Prevent self-review** off, because the
     team is small. Whoever created the release may then approve it.
   - **Allow administrators to bypass** turned off.
   - Deployment branches and tags: **Selected branches and tags**, with the tag pattern `[0-9]*` and
     no branch.
2. **Trusted publisher.** An owner of the gem opens `permit-sdk` on RubyGems, chooses **Trusted
   publishers**, and creates one for GitHub Actions: repository owner `permitio`, repository name
   `permit-ruby`, workflow file name `release.yaml`, environment `release`. The gem should have two
   owners, who are named people and sign in with a second factor.
3. **Allowed actions.** The repository runs only selected actions. The list needs those in
   [.github/workflows](.github/workflows/), also `actions/attest`, `actions/configure-pages`,
   `actions/upload-pages-artifact`, `actions/deploy-pages` and
   `rubygems/configure-rubygems-credentials`.
4. **Pages.** In **Settings**, **Pages**, choose **GitHub Actions** as the source. The environment
   `github-pages` needs the branch `main` and the tag pattern `[0-9]*`, because a release runs on
   its tag.
5. **Immutable releases.** Keep them turned on in the general settings. The reference workflow
   checks the signature that GitHub gives to such a release.
6. **Tag rule.** Keep the rule that lets only administrators create, move or delete a version tag.
7. **Old secrets.** Delete the repository secrets that no workflow reads. The workflows read
   `PERMITIO_RND_SLACK_WEBHOOK_URL` and `PERMITIO_SECURITY_ALERTS_SLACK_WEBHOOK_URL`, which the
   organization shares with this repository.
8. **Rehearse**, and then release a candidate, such as `1.0.0.rc1`, to try the second half too.

The rule for `main` requires the check `CI`, the last job of the [CI
workflow](.github/workflows/ci.yml), which waits for the others. A new job needs no change of the
rule.

[advisories]: https://github.com/permitio/permit-ruby/security/advisories
[reference]: https://permitio.github.io/permit-ruby/
[trusted]: https://guides.rubygems.org/trusted-publishing/
[versions]: https://rubygems.org/gems/permit-sdk/versions
