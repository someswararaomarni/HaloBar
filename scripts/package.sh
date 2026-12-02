#!/bin/bash
# Zips the app for a GitHub release and writes the Homebrew cask with the matching sha256.
# Usage: VERSION=1.0.0 GITHUB_REPO=you/HaloBar scripts/package.sh
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
REPO="${GITHUB_REPO:-YOUR_GITHUB_USER/HaloBar}"
VERSION="$VERSION" scripts/build.sh
ZIP="dist/HaloBar-${VERSION}.zip"
rm -f "$ZIP"
ditto -c -k --keepParent dist/HaloBar.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)
sed -e "s|__VERSION__|${VERSION}|g" -e "s|__SHA256__|${SHA}|g" -e "s|__REPO__|${REPO}|g" \
    Casks/halobar.rb.template > Casks/halobar.rb
echo "Packaged $ZIP"
echo "sha256 $SHA"
echo "Cask written to Casks/halobar.rb"
