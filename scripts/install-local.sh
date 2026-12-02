#!/bin/bash
# Installs BudsBar through Homebrew from this checkout (no GitHub needed), via a local tap.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}" scripts/package.sh >/dev/null
ZIP="$(pwd)/dist/BudsBar-${VERSION:-1.0.0}.zip"; ZIP="${ZIP// /%20}"
TAP_DIR="$(brew --repository)/Library/Taps/local/homebrew-budsbar"
[ -d "$TAP_DIR" ] || brew tap-new --no-git local/budsbar >/dev/null
mkdir -p "$TAP_DIR/Casks"
sed -e "s|url \".*\"|url \"file://${ZIP}\"|" Casks/budsbar.rb > "$TAP_DIR/Casks/budsbar.rb"
brew reinstall --cask local/budsbar/budsbar 2>/dev/null || brew install --cask local/budsbar/budsbar
open /Applications/BudsBar.app
