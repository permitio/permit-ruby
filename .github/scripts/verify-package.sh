#!/usr/bin/env bash
set -euo pipefail

# Checks that RubyGems has the tested gem as $VERSION, and that GitHub and RubyGems have signatures
# of it. It waits up to 20 minutes for the index, which Bundler needs to find a version.
fail() {
  echo "::error::$1"
  exit 1
}
scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
bash "$scripts/check-files.sh" candidate "$DIGEST"
gem=candidate/dist/permit-sdk-$VERSION.gem

published=
for _ in {1..80}; do
  published=$(bash "$scripts/published-sha.sh" "$VERSION") || published=
  if [[ -n $published ]]; then break; fi
  sleep 15
done
if [[ -z $published ]]; then
  fail "RubyGems does not list $VERSION yet. Look at https://rubygems.org/gems/permit-sdk/versions."
fi
if ! sha256sum --check - <<<"$published  $gem"; then
  fail "RubyGems lists another gem as $VERSION. Do not announce it, and find the reason."
fi

get() {
  curl --fail --silent --show-error --location --proto '=https' --retry 10 --retry-delay 10 \
    --retry-all-errors --max-time 30 "$1"
}
get "https://rubygems.org/downloads/permit-sdk-$VERSION.gem" >"$RUNNER_TEMP/downloaded.gem"
if ! cmp "$gem" "$RUNNER_TEMP/downloaded.gem"; then
  fail "RubyGems serves another gem as $VERSION. Do not announce it, and find the reason."
fi
if ! get "https://rubygems.org/api/v1/attestations/permit-sdk-$VERSION.json" |
  jq -e 'type == "array" and length > 0' >/dev/null; then
  fail "RubyGems has no signature of $VERSION."
fi

for type in https://slsa.dev/provenance/v1 https://cyclonedx.org/bom; do
  gh attestation verify "$gem" --repo "$GITHUB_REPOSITORY" --source-digest "$GITHUB_SHA" \
    --signer-workflow "$GITHUB_REPOSITORY/.github/workflows/release.yaml" --predicate-type "$type"
done
