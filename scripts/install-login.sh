#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

label=net.jamesbrooks.agent-critters
plist=~/Library/LaunchAgents/$label.plist
binary="$PWD/build/AgentCritters.app/Contents/MacOS/AgentCritters"
[ -x "$binary" ] || scripts/build-app.sh

cat > "$plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>$binary</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
PLIST

pkill -x AgentCritters || true
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "Installed $plist"
