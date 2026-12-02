#!/bin/bash
# Runs the unit tests. With only the Command Line Tools installed, SwiftPM doesn't always find
# the swift-testing macro plugin, so point the compiler at it explicitly when it's there.
set -euo pipefail
cd "$(dirname "$0")/.."
P="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$P" ]; then swift test -Xswiftc -plugin-path -Xswiftc "$P" "$@"; else swift test "$@"; fi
