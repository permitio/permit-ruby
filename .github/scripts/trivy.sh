#!/usr/bin/env bash
set -euo pipefail

# Exit 2 for an incomplete scan, 1 for fixable high or critical findings.
trap 'echo "Trivy could not finish the dependency scan." >&2; exit 2' ERR
report="${1:?Pass the path for the Trivy JSON report}"
scan=$(mktemp -d "$RUNNER_TEMP/locks.XXXXXXXX")
mkdir -p "$scan/.github/scripts"
cp Gemfile.lock "$scan/"
cp .github/scripts/{pnpm-lock.yaml,package.json} "$scan/.github/scripts/"
for resolution in lowest-direct highest; do
  mkdir "$scan/$resolution"
  ruby .github/scripts/resolve.rb "$resolution" >"$scan/$resolution/Gemfile"
  BUNDLE_FROZEN=false BUNDLE_GEMFILE="$scan/$resolution/Gemfile" bundle lock --add-checksums
done
trivy fs --scanners vuln --pkg-types library --list-all-pkgs --include-dev-deps \
  --format json --output "$report" --ignorefile /dev/null --ignore-unfixed=false "$scan"

if ! jq -e '
  .SchemaVersion == 2 and (.Results | length == 4) and
  ([.Results[] | select(.Type == "bundler" and any(.Packages[]; .Name == "typhoeus")) | .Target]
    | sort == ["Gemfile.lock", "highest/Gemfile.lock", "lowest-direct/Gemfile.lock"]) and
  any(.Results[]; .Target == "Gemfile.lock" and any(.Packages[]; .Name == "rubocop")) and
  any(.Results[]; .Type == "pnpm" and .Target == ".github/scripts/pnpm-lock.yaml" and
    any(.Packages[]; .Name == "typescript")) and
  all(.Results[]; .Vulnerabilities == null or (.Vulnerabilities | type == "array"))
' "$report" >/dev/null; then
  echo 'Trivy did not scan both lockfiles and both consumer dependency sets.' >&2
  exit 2
fi
jq '.Results[] | {Target, packages: (.Packages | length), findings: (.Vulnerabilities | length)}' \
  "$report"
if jq -e 'any(.Results[].Vulnerabilities[]?;
  (.Severity == "HIGH" or .Severity == "CRITICAL") and (.FixedVersion | length > 0))' \
  "$report" >/dev/null; then
  echo '::error::Fixable high or critical vulnerabilities found.' >&2
  marker=$(uuidgen)
  echo "::stop-commands::$marker"
  jq '.Results[].Vulnerabilities[]? | {PkgName,VulnerabilityID,Severity,FixedVersion}' "$report"
  echo "::$marker::"
  exit 1
fi
