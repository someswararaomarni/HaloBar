#!/bin/bash
# Installs HaloBar through Homebrew from this checkout (no GitHub needed), via a local tap.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}" scripts/package.sh >/dev/null
ZIP="$(pwd)/dist/HaloBar-${VERSION:-1.0.0}.zip"; ZIP="${ZIP// /%20}"
TAP_DIR="$(brew --repository)/Library/Taps/local/homebrew-halobar"
[ -d "$TAP_DIR" ] || brew tap-new --no-git local/halobar >/dev/null
mkdir -p "$TAP_DIR/Casks"
sed -e "s|url \".*\"|url \"file://${ZIP}\"|" Casks/halobar.rb > "$TAP_DIR/Casks/halobar.rb"
brew reinstall --cask local/halobar/halobar 2>/dev/null || brew install --cask local/halobar/halobar
open /Applications/HaloBar.app
