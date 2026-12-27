#!/usr/bin/env bash
set -euo pipefail

# Checks that a folder has the files of the tested build, and nothing else. The digest comes from
# an output of the build, so a replaced artifact cannot vouch for itself.
if [[ $# -ne 2 ]]; then
  echo 'Usage: check-files.sh <folder> <SHA-256 of its SHA256SUMS>' >&2
  exit 2
fi
cd "$1"
printf '%s  SHA256SUMS\n' "$2" | sha256sum --check -
sha256sum --check SHA256SUMS
listed=$(cut -c 67- SHA256SUMS | LC_ALL=C sort)
found=$(find . ! -type d ! -path ./SHA256SUMS | cut -c 3- | LC_ALL=C sort)
if [[ $found != "$listed" ]]; then
  echo "::error::$1 has files that its manifest does not list."
  exit 1
fi
