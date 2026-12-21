#!/usr/bin/env bash
set -euo pipefail

version=$(ruby -e "puts Gem::Specification.load('permit-sdk.gemspec').version")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
mkdir -p dist
file="dist/permit-sdk-$version.gem"
SOURCE_DATE_EPOCH=$(git log -1 --format=%ct)
export SOURCE_DATE_EPOCH
gem build --strict --output "$file" permit-sdk.gemspec
ruby -rrubygems/package - "$file" "$version" <<'RUBY'
package = Gem::Package.new(ARGV.fetch(0))
package.verify
abort 'Unexpected gem identity' unless package.spec.full_name == "permit-sdk-#{ARGV.fetch(1)}"
expected = Dir['lib/**/*.rb'] + %w[LICENSE README.md]
abort 'Unexpected gem contents' unless package.contents.sort == expected.sort
RUBY

# Resolve the installed gem's dependencies locally, without any development tools.
consumer=$(mktemp -d "$RUNNER_TEMP/consumer.XXXXXXXX")
(
  export GEM_HOME="$consumer/gems" GEM_PATH="$consumer/gems"
  gem install "$file" --no-document
  cd "$consumer"
  ruby -rpermit-sdk -e 'abort "Missing SDK" unless defined?(Permit)'
  mkdir runtime
  printf 'source "https://rubygems.org"\ngem "permit-sdk", "%s"\n' "$version" >runtime/Gemfile
  unset BUNDLE_PATH
  BUNDLE_FROZEN=false BUNDLE_PATH__SYSTEM=true BUNDLE_GEMFILE="$PWD/runtime/Gemfile" \
    bundle lock --local
)
trivy fs --format cyclonedx --scanners vuln --output sbom.cdx.json \
  --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed "$consumer/runtime"
jq -e 'any(.components[]; .name == "typhoeus")' sbom.cdx.json
