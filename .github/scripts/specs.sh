#!/usr/bin/env bash
set -euo pipefail

# Runs all specs with the warnings of Ruby on, and stops at the first failure. It also fails for a
# warning about our own files, and for a spec that did not run. Only the wire cases may be pending,
# for the reason null_left_out.
fail() {
  echo "::error::$1"
  exit 1
}
report=$RUNNER_TEMP/specs.json
warnings=$RUNNER_TEMP/warnings.txt

status=0
RUBYOPT=-w bundle exec rspec --fail-fast --format progress --format json --out "$report" \
  2>"$warnings" || status=$?
cat "$warnings" >&2
if ((status != 0)); then exit "$status"; fi

own=$(sed -nE "s,^$PWD/((lib|spec)/[^:]*):[0-9]+: warning: .*,\1,p" "$warnings" | sort -u)
if [[ -n $own ]]; then fail "Ruby warns about these files: ${own//$'\n'/, }"; fi

files=$(find spec -name '*_spec.rb' | LC_ALL=C sort | jq -Rn '[inputs]')
cases=$(jq -s 'map(.cases | length) | add' api-specs/conformance/*.json)
problems=$(jq -r --argjson files "$files" --argjson cases "$cases" '
  "spec/conformance_spec.rb" as $wire
  | [.examples[] | .file_path |= ltrimstr("./")] as $examples
  | ($files - ($examples | map(.file_path)) | .[] | "\(.) ran no example."),
    ($examples | map(select(.file_path == $wire)) | length
      | select(. != $cases) | "\(.) of \($cases) wire cases ran."),
    ($examples[] | select(.status != "passed")
      | select((.file_path == $wire and
          (.pending_message // "" | startswith("null_left_out: "))) | not)
      | "\(.file_path) left out an example: \(.pending_message // "no reason")")
' "$report")
if [[ -n $problems ]]; then fail "${problems//$'\n'/ }"; fi

if [[ -n ${COVERAGE-} && ! -s coverage/.last_run.json ]]; then
  fail 'The coverage was not measured.'
fi
