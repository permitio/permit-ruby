#!/usr/bin/env bash
set -euo pipefail

# Uploads the tested gem of $VERSION to RubyGems, with the signature in the file $SIGNATURE. RubyGems
# refuses a signature that is not of this workflow. A second run finds the gem and uploads nothing.
scripts=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
gem=candidate/dist/permit-sdk-$VERSION.gem
tested=$(sha256sum "$gem" | cut -d ' ' -f 1)
published=$(bash "$scripts/published-sha.sh" "$VERSION")
case $published in
'') gem push --host https://rubygems.org --attestation "$SIGNATURE" "$gem" ;;
"$tested") echo "RubyGems has this gem already." ;;
*)
  echo "::error::RubyGems has another gem as $VERSION. Find out who published it."
  exit 1
  ;;
esac
