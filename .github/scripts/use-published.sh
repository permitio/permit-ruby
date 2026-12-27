#!/usr/bin/env bash
set -euo pipefail

# Adds permit-sdk $VERSION from RubyGems to an empty application, and runs an example with it.
scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
application=$(mktemp -d "$RUNNER_TEMP/application.XXXXXXXX")
cd "$application"
export BUNDLE_PATH=vendor
bundle init
bundle add permit-sdk --version "= $VERSION"
bundle exec ruby "$scripts/check_example.rb"
