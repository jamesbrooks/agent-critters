#!/bin/bash
# Usage: scripts/build-app.sh [build-number]   (or BUILD_NUMBER=N; ARCHS="arm64 x86_64" for a universal app)
set -euo pipefail
cd "$(dirname "$0")/.."

build_number=${1:-${BUILD_NUMBER:-}}
if [ -n "$build_number" ]; then
  [[ "$build_number" =~ ^[1-9][0-9]*$ ]] || { echo "Build number must be a positive integer, got '$build_number'" >&2; exit 1; }
  version="build-$build_number"
else
  build_number=0
  version=0.1.0
fi

arch_flags=()
for arch in ${ARCHS:-}; do arch_flags+=(--arch "$arch"); done

swift build -c release ${arch_flags[@]+"${arch_flags[@]}"}
bin=$(swift build -c release ${arch_flags[@]+"${arch_flags[@]}"} --show-bin-path)
app=build/AgentCritters.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/AgentCritters" "$app/Contents/MacOS/AgentCritters"
cp -R "$bin/AgentCritters_AgentCritters.bundle" "$app/Contents/Resources/"
cp scripts/agent-critters "$app/Contents/Resources/agent-critters"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>AgentCritters</string>
  <key>CFBundleIdentifier</key><string>net.jamesbrooks.agent-critters</string>
  <key>CFBundleExecutable</key><string>AgentCritters</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleVersion</key><string>$build_number</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app ($version)"
