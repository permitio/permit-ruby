#!/usr/bin/env bash
set -euo pipefail

# Checks that this commit can be released as the version that it declares. A release also has to
# agree with its tag. A rehearsal is a manual run without a tag. It changes nothing.
fail() {
  echo "::error::$1"
  exit 1
}
scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

version=$(sed -n "s/^ *VERSION = '\(.*\)'$/\1/p" lib/permit/version.rb)
number='(0|[1-9][0-9]*)'
if [[ ! $version =~ ^$number\.$number\.$number(\.rc[1-9][0-9]*)?$ ]]; then
  fail "lib/permit/version.rb needs a version such as 1.2.3 or 1.2.3.rc1, and has '$version'."
fi

case $GITHUB_EVENT_NAME in
release)
  if [[ $RELEASE_TAG != "$version" || $GITHUB_REF != "refs/tags/$version" ]]; then
    fail "The tag is $RELEASE_TAG, but lib/permit/version.rb has $version."
  fi
  prerelease=false
  if [[ $version == *.rc* ]]; then prerelease=true; fi
  if [[ $RELEASE_PRERELEASE != "$prerelease" ]]; then
    fail 'Mark a release candidate as a pre-release on GitHub, and no other version.'
  fi
  ;;
workflow_dispatch) ;;
*) fail "A release cannot start from a $GITHUB_EVENT_NAME event." ;;
esac

if ! git merge-base --is-ancestor "$GITHUB_SHA" origin/main; then
  fail "The commit $GITHUB_SHA is not on main."
fi

# A release candidate has the notes of its final version.
heading="## ${version%%.rc*}"
if ! awk -v heading="$heading" '
  /^## / {inside = ($0 == heading); next}
  inside && NF {found = 1}
  END {exit !found}' CHANGELOG.md; then
  fail "CHANGELOG.md needs notes under '$heading'."
fi

published=$(bash "$scripts/published-sha.sh" "$version")
if [[ -n $published ]]; then
  fail "RubyGems has $version already. A version never changes, so release a new one."
fi

checks=$(gh api \
  "repos/$GITHUB_REPOSITORY/commits/$GITHUB_SHA/check-runs?check_name=CI&filter=latest")
if ! jq -e '[.check_runs[] | select(.app.slug == "github-actions")]
  | length > 0 and all(.[]; .conclusion == "success")' <<<"$checks" >/dev/null; then
  fail "The check CI has not passed on $GITHUB_SHA. Wait for it or fix it, then run this again."
fi

echo "version=$version" >>"$GITHUB_OUTPUT"
echo "This commit can be released as $version."
