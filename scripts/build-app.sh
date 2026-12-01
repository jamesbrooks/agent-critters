#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=build/DeskCrabs.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/DeskCrabs "$app/Contents/MacOS/DeskCrabs"
cp -R .build/release/DeskCrabs_DeskCrabs.bundle "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>DeskCrabs</string>
  <key>CFBundleIdentifier</key><string>net.jamesbrooks.desk-crabs</string>
  <key>CFBundleExecutable</key><string>DeskCrabs</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
