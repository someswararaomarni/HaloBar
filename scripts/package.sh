#!/bin/bash
# Zips the app for a GitHub release and writes the Homebrew cask with the matching sha256.
# Usage: VERSION=1.0.0 GITHUB_REPO=you/BudsBar scripts/package.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
REPO="${GITHUB_REPO:-YOUR_GITHUB_USER/BudsBar}"
VERSION="$VERSION" scripts/build.sh
ZIP="dist/BudsBar-${VERSION}.zip"
rm -f "$ZIP"
ditto -c -k --keepParent dist/BudsBar.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
sed -e "s|__VERSION__|${VERSION}|g" -e "s|__SHA256__|${SHA}|g" -e "s|__REPO__|${REPO}|g" \
    Casks/budsbar.rb.template > Casks/budsbar.rb
echo "Packaged $ZIP"
echo "sha256 $SHA"
echo "Cask written to Casks/budsbar.rb"
