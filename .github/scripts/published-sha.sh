#!/usr/bin/env bash
set -euo pipefail

# Prints the SHA-256 of a version of permit-sdk from the index of RubyGems, which Bundler reads. It
# prints nothing for a version that is not there, and fails if it cannot know.
version=$1
index=$(curl --fail --silent --show-error --proto '=https' --retry 3 --max-time 30 \
  https://index.rubygems.org/info/permit-sdk)
while read -r listed facts; do
  if [[ $listed != "$version" ]]; then continue; fi
  if [[ ! $facts =~ [,|]checksum:([0-9a-f]{64})(,|$) ]]; then
    echo "::error::The index of RubyGems has no checksum for $version." >&2
    exit 1
  fi
  echo "${BASH_REMATCH[1]}"
done <<<"$index"
