#!/bin/bash
# Builds a universal, ad-hoc signed HaloBar.app into dist/.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-1.0.0}"
APP="dist/HaloBar.app"

[ -f Resources/AppIcon.icns ] || swift scripts/make-icon.swift Resources/AppIcon.icns

swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/HaloBar"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/HaloBar"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>HaloBar</string>
  <key>CFBundleDisplayName</key><string>HaloBar</string>
  <key>CFBundleIdentifier</key><string>app.halobar.HaloBar</string>
  <key>CFBundleExecutable</key><string>HaloBar</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
  <key>NSSupportsSuddenTermination</key><false/>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSBluetoothAlwaysUsageDescription</key><string>HaloBar talks to your earbuds over Bluetooth to show battery and change their settings.</string>
  <key>NSHumanReadableCopyright</key><string>MIT License</string>
  <key>CFBundleURLTypes</key>
  <array><dict>
    <key>CFBundleURLName</key><string>app.halobar.HaloBar</string>
    <key>CFBundleURLSchemes</key><array><string>halobar</string></array>
  </dict></array>
</dict>
</plist>
PLIST
# Widget extension: built with swiftc (SwiftPM can't make .appex bundles), sandboxed, signed before the app.
WIDGET="$APP/Contents/PlugIns/HaloBarWidget.appex"
mkdir -p "$WIDGET/Contents/MacOS"
WTMP="$(mktemp -d)"
for arch in arm64 x86_64; do
  swiftc -O -parse-as-library -target "$arch-apple-macos14.0" -sdk "$(xcrun --show-sdk-path)" -module-name HaloBarWidget \
    -Xlinker -application_extension -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation -framework WidgetKit -framework SwiftUI Widget/HaloBarWidget.swift -o "$WTMP/$arch"
done
lipo -create "$WTMP/arm64" "$WTMP/x86_64" -output "$WIDGET/Contents/MacOS/HaloBarWidget"
rm -rf "$WTMP"
cat > "$WIDGET/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>app.halobar.HaloBar.Widget</string>
  <key>CFBundleExecutable</key><string>HaloBarWidget</string>
  <key>CFBundleName</key><string>HaloBar</string>
  <key>CFBundleDisplayName</key><string>HaloBar</string>
  <key>CFBundlePackageType</key><string>XPC!</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleSupportedPlatforms</key><array><string>MacOSX</string></array>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSExtension</key><dict><key>NSExtensionPointIdentifier</key><string>com.apple.widgetkit-extension</string></dict>
</dict>
</plist>
PLIST
codesign --force --sign - --entitlements Widget/Widget.entitlements "$WIDGET"
codesign --force --sign - "$APP"
echo "Built $APP ($VERSION)"
