#!/usr/bin/env bash
set -euo pipefail

cd "$RUNNER_TEMP/candidate"
printf '%s  SHA256SUMS\n' "$DIGEST" | sha256sum -c -
sha256sum -c SHA256SUMS
[[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
file="permit-sdk-$VERSION.gem"
gh attestation verify "dist/$file" --repo "$GITHUB_REPOSITORY" --source-digest "$GITHUB_SHA"
gh attestation verify "dist/$file" --repo "$GITHUB_REPOSITORY" --source-digest "$GITHUB_SHA" \
  --predicate-type https://cyclonedx.org/bom
curl --proto '=https' --fail --silent --show-error --location --retry 10 --retry-delay 10 \
  --retry-all-errors --max-time 30 --retry-max-time 180 \
  "https://rubygems.org/downloads/$file" --output downloaded
if ! cmp -s "dist/$file" downloaded; then
  echo "::error::RubyGems bytes differ for $file. Investigate before publishing again." >&2
  exit 1
fi
