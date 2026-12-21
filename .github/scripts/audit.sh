#!/usr/bin/env bash
set -euo pipefail

# Exit 0 for clean, 1 for findings, 2 for an incomplete scan.
if [[ $# -ne 1 || -z $1 || ! -s Gemfile.lock ]]; then
  echo 'Run bash .github/scripts/audit.sh <report.json> beside a nonempty Gemfile.lock.' >&2
  exit 2
fi

# Insecure source URLs may include credentials. Only upload the reduced report.
raw=$(mktemp) || exit 2
trap 'unlink "$raw"' EXIT
status=0
bundle exec bundle-audit check --update --quiet --format json --output "$raw" || status=$?
node .github/scripts/ruby-audit.ts "$raw" "$status" "$1"
