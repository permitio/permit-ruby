#!/usr/bin/env bash
set -euo pipefail

# Builds dist/permit-sdk-<version>.gem from the last commit, and checks that a second build is the
# same, that only the expected files are in it, and that it works in an empty folder.
version=$(ruby -r ./lib/permit/version -e 'puts Permit::VERSION')
if [[ ! $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.rc[1-9][0-9]*)?$ ]]; then
  echo "::error::A version has the form 1.2.3 or 1.2.3.rc1, and not $version."
  exit 1
fi
SOURCE_DATE_EPOCH=$(git log -1 --format=%ct)
export SOURCE_DATE_EPOCH
work=$(mktemp -d "$RUNNER_TEMP/build.XXXXXXXX")
for build in first second; do
  mkdir "$work/$build"
  git archive HEAD | tar -x -C "$work/$build"
  (cd "$work/$build" && gem build --strict --output "$work/$build.gem" permit-sdk.gemspec)
done
if ! cmp "$work/first.gem" "$work/second.gem"; then
  echo '::error::Two builds of the same commit are not the same.'
  exit 1
fi
mkdir -p dist
file=dist/permit-sdk-$version.gem
cp "$work/first.gem" "$file"

ruby -r rubygems/package - "$file" "$version" <<'RUBY'
package = Gem::Package.new(ARGV.fetch(0))
package.verify
name = package.spec.full_name
abort "::error::The gem is #{name}." unless name == "permit-sdk-#{ARGV.fetch(1)}"
tracked = IO.popen(%w[git ls-files lib sig CHANGELOG.md LICENSE README.md], &:readlines)
wrong = (package.contents | tracked.map(&:chomp)) - (package.contents & tracked.map(&:chomp))
abort "::error::The gem and the repository differ in #{wrong.join(', ')}." if wrong.any?
RUBY

# The gems of this folder are the ones that an application gets.
(
  export GEM_HOME="$work/gems" GEM_PATH="$work/gems"
  gem install "$file" --no-document
  ruby .github/scripts/check_example.rb
  mkdir "$work/application"
  printf 'source "https://rubygems.org"\ngem "permit-sdk", "%s"\n' "$version" \
    >"$work/application/Gemfile"
  unset BUNDLE_PATH
  BUNDLE_FROZEN=false BUNDLE_PATH__SYSTEM=true BUNDLE_GEMFILE="$work/application/Gemfile" \
    bundle lock --local
)
trivy fs --format cyclonedx --scanners vuln --output sbom.cdx.json \
  --exit-code 1 --severity HIGH,CRITICAL --ignore-unfixed "$work/application"
if ! jq -e 'any(.components[]; .name == "json")' sbom.cdx.json >/dev/null; then
  echo '::error::The list of dependencies does not have json.'
  exit 1
fi
