#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
app=build/AgentCritters.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp .build/release/AgentCritters "$app/Contents/MacOS/AgentCritters"
cp -R .build/release/AgentCritters_AgentCritters.bundle "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>AgentCritters</string>
  <key>CFBundleIdentifier</key><string>net.jamesbrooks.agent-critters</string>
  <key>CFBundleExecutable</key><string>AgentCritters</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
