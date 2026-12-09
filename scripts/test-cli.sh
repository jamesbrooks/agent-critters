#!/bin/bash
# Tests scripts/agent-critters in a throwaway HOME with a test label. Usage: scripts/test-cli.sh [release.zip]
# shellcheck disable=SC2001,SC2016,SC2034
set -euo pipefail
cd "$(dirname "$0")/.."

cli=$PWD/scripts/agent-critters
work=$(mktemp -d)
real_prefs=$HOME/Library/Preferences
export HOME=$work/home AGENT_CRITTERS_LABEL=net.jamesbrooks.agent-critters.test-$$ AGENT_CRITTERS_REPO=invalid/invalid
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset GITHUB_TOKEN AGENT_CRITTERS_APPS AGENT_CRITTERS_BIN AGENT_CRITTERS_LATEST
mkdir -p "$HOME"
app=$HOME/Applications/AgentCritters.app
plist=$HOME/Library/LaunchAgents/$AGENT_CRITTERS_LABEL.plist
failures=0

cleanup() {
  launchctl bootout "gui/$(id -u)/$AGENT_CRITTERS_LABEL" 2>/dev/null || true
  defaults delete "$AGENT_CRITTERS_LABEL" >/dev/null 2>&1 || true
  # cfprefsd writes to the real home whatever HOME says, and delete leaves the file
  rm -f "$real_prefs/$AGENT_CRITTERS_LABEL.plist"
  rm -rf "$work"
}
trap cleanup EXIT

pass() { echo "ok   $1"; }
fail() { echo "FAIL $1"; failures=$((failures + 1)); }

# expect NAME STATUS PATTERN -- command...: checks the exit status and that the output matches PATTERN
expect() {
  local name=$1 want=$2 pattern=$3 out status=0
  shift 4
  out=$("$@" 2>&1) || status=$?
  if [ "$status" = "$want" ] && grep -qE -- "$pattern" <<<"$out"; then pass "$name"; else
    fail "$name (exit $status, wanted $want)"; sed 's/^/     /' <<<"$out"
  fi
}

check() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

fake_zip() {
  local build=$1 out=$2 quarantine=${3:-} dir
  dir=$(mktemp -d "$work/fake.XXXX")
  mkdir -p "$dir/AgentCritters.app/Contents/MacOS" "$dir/AgentCritters.app/Contents/Resources"
  printf '#!/bin/sh\n[ "$1" = --critters ] && { echo "crab: classic"; exit 0; }\n[ "$1" = --village ] && { echo "village: $*"; exit 0; }\nwhile :; do sleep 1; done\n' > "$dir/AgentCritters.app/Contents/MacOS/AgentCritters"
  chmod +x "$dir/AgentCritters.app/Contents/MacOS/AgentCritters"
  cp "$cli" "$dir/AgentCritters.app/Contents/Resources/agent-critters"
  cat > "$dir/AgentCritters.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>AgentCritters</string>
  <key>CFBundleIdentifier</key><string>$AGENT_CRITTERS_LABEL</string>
  <key>CFBundleShortVersionString</key><string>build-$build</string>
  <key>CFBundleVersion</key><string>$build</string>
</dict></plist>
PLIST
  codesign --force --sign - "$dir/AgentCritters.app" 2>/dev/null
  ditto -c -k --keepParent "$dir/AgentCritters.app" "$out"
  [ -z "$quarantine" ] || xattr -w com.apple.quarantine "0083;00000000;Safari;" "$out"
  (cd "$(dirname "$out")" && shasum -a 256 "$(basename "$out")" > "$(basename "$out").sha256")
}

fake_zip 7 "$work/b7/AgentCritters.zip"
fake_zip 8 "$work/b8/AgentCritters.zip" quarantine
fake_zip 9 "$work/bad/AgentCritters.zip"
echo "0000000000000000000000000000000000000000000000000000000000000000  AgentCritters.zip" > "$work/bad/AgentCritters.zip.sha256"

expect "help" 0 "^Usage:" -- "$cli" help
expect "no arguments shows help" 0 "^Usage:" -- "$cli"
expect "unknown command" 2 "unknown command 'fly'" -- "$cli" fly
expect "bad tag" 2 "isn't a release tag" -- "$cli" install build-x
expect "status before install" 3 "isn't installed" -- "$cli" status
expect "start before install" 3 "isn't installed" -- "$cli" start
expect "critters before install" 1 "isn't installed" -- "$cli" critters
expect "update without access" 1 "couldn't get a release" -- "$cli" update
expect "village before install" 1 "isn't installed" -- "$cli" village ledger
expect "village needs a command" 2 "village needs a command" -- "$cli" village
expect "village forget bad option" 2 "only takes --yes" -- "$cli" village forget --all

expect "config lists every setting" 0 "^arrivals" -- "$cli" config
check "config lists 28 settings" '[ "$("$cli" config | wc -l | tr -d " ")" = 28 ]'
expect "config unknown key" 2 "unknown setting 'colour'" -- "$cli" config colour
expect "config bad enum" 2 "hush, pill, minimal" -- "$cli" config labels round
expect "config sets enum" 0 "Set labels to bubble" -- "$cli" config labels Bubble
expect "config shows a set value" 0 "^labels +bubble +default hush" -- "$cli" config labels
expect "config number out of range" 2 "0.25 to 4" -- "$cli" config speed 9
expect "config number not a number" 2 "isn't a valid speed" -- "$cli" config speed fast
expect "config sets number" 0 "Set speed to 1.5" -- "$cli" config speed 1.5
expect "config bad set item" 2 "isn't a valid interactions" -- "$cli" config interactions wave,hug
expect "config sets list" 0 "Set interactions to wave,dance" -- "$cli" config interactions "wave, dance"
expect "config bool alias" 0 "Set labelTokens to false" -- "$cli" config labelTokens no
expect "config autoUpdate defaults off" 0 "^autoUpdate +false" -- "$cli" config autoUpdate
expect "config turns on autoUpdate" 0 "Set autoUpdate to true" -- "$cli" config autoUpdate on
expect "config mode defaults to simple" 0 "^mode +simple" -- "$cli" config mode
expect "config sets village mode" 0 "Set mode to village" -- "$cli" config mode Village
expect "config sets a shortcut" 0 "Set villageKey to cmd\+shift\+p" -- "$cli" config villageKey "cmd+shift+p"
expect "config refuses a shortcut with no modifier" 2 "isn't a valid villageKey" -- "$cli" config villageKey "shift+p"
check "config writes to defaults" '[ "$(defaults read "$AGENT_CRITTERS_LABEL" speed)" = 1.5 ]'
expect "config reset one" 0 "Reset labels to its default \(hush\)" -- "$cli" config --reset labels
check "config reset removed it" '! defaults read "$AGENT_CRITTERS_LABEL" labels >/dev/null 2>&1'
expect "config reset all" 0 "Reset every setting" -- "$cli" config --reset
check "config reset all removed them" '! defaults read "$AGENT_CRITTERS_LABEL" speed >/dev/null 2>&1'
expect "config too many values" 2 "one value" -- "$cli" config critters crabs frog

expect "install from zip" 0 "Installed build-7 to ~/Applications/AgentCritters.app" -- "$cli" install --zip "$work/b7/AgentCritters.zip" --no-start
check "app installed" '[ -x "$app/Contents/MacOS/AgentCritters" ]'
check "LaunchAgent points at the app" 'grep -q "<string>$app/Contents/MacOS/AgentCritters</string>" "$plist"'
check "CLI installed" '[ -x "$HOME/.local/bin/agent-critters" ] && cmp -s "$HOME/.local/bin/agent-critters" "$cli"'
expect "PATH hint" 0 "isn't on your PATH" -- "$cli" install --zip "$work/b7/AgentCritters.zip" --no-start
expect "version" 0 "Installed: build-7" -- env AGENT_CRITTERS_LATEST=build-8 "$cli" version
expect "version suggests update" 0 "agent-critters update" -- env AGENT_CRITTERS_LATEST=build-8 "$cli" version
expect "update when current" 0 "Already up to date \(build-7\)" -- env AGENT_CRITTERS_LATEST=build-7 "$cli" update
expect "checksum mismatch" 1 "doesn't match its SHA-256" -- "$cli" install --zip "$work/bad/AgentCritters.zip" --no-start
check "mismatch left the app alone" '[ "$(defaults read "$app/Contents/Info.plist" CFBundleVersion)" = 7 ]'
expect "update in place" 0 "Updated build-7 to build-8" -- "$cli" install --zip "$work/b8/AgentCritters.zip" --no-start
expect "quarantine removed" 0 "Removed the quarantine flag" -- "$cli" install --zip "$work/b8/AgentCritters.zip" --no-start
expect "critters lists them" 0 "^crab: classic" -- "$cli" critters
plutil -replace CFBundleVersion -string 4 "$app/Contents/Info.plist"
expect "critters needs build-5" 1 "can't list critters" -- "$cli" critters
plutil -replace CFBundleVersion -string 8 "$app/Contents/Info.plist"
expect "critters takes no arguments" 2 "takes no arguments" -- "$cli" critters all
expect "village ledger runs the app" 0 "^village: --village ledger$" -- "$cli" village ledger
expect "village passes other commands on" 0 "^village: --village peek now$" -- "$cli" village peek now
expect "village forget --yes" 0 "^village: --village forget$" -- "$cli" village forget --yes
plutil -replace CFBundleVersion -string 7 "$app/Contents/Info.plist"
expect "village needs build-8" 1 "has no village" -- "$cli" village ledger
plutil -replace CFBundleVersion -string 8 "$app/Contents/Info.plist"
expect "village forget asks first" 0 "Kept the village files" -- sh -c 'echo n | "$1" village forget' sh "$cli"
expect "village forget when told yes" 0 "village: --village forget" -- sh -c 'echo y | "$1" village forget' sh "$cli"
check "no quarantine left" '! xattr -r "$app" | grep -q com.apple.quarantine'

# The real app's village commands, against a throwaway village folder.
binary=$PWD/.build/debug/AgentCritters
if [ -x "$binary" ] && grep -qa -- --village "$binary"; then
  export AGENT_CRITTERS_VILLAGE_DIR=$work/village
  today=$(date -v-4H +%Y-%m-%d)
  expect "app ledger with no day file" 0 "No village ledger for $today" -- "$binary" --village ledger
  mkdir -p "$work/village/days"
  cat > "$work/village/days/$today.json" <<JSON
{"v":1,"day":"$today","tz":"+10:30","seed":7,"clans":{"k3f9a":{"hamlet":"Mossbury","hue":27},"k81c0":{"hamlet":"Pebblewick","hue":174}},
 "cols":["slot","clan","edits","commits","agents","workSec"],
 "b":[["08:00","k3f9a",14,1,2,780],["08:00","k81c0",3,0,1,900],["25:15","k3f9a",2,0,1,60]]}
JSON
  expect "app ledger per hamlet" 0 "^Mossbury \(k3f9a\) +edits 16  commits 1  agents 2  work 14m" -- "$binary" --village ledger
  expect "app ledger totals" 0 "^Total +edits 19  commits 1  agents 3  work 29m" -- "$binary" --village ledger
  expect "app unknown village command" 2 "Unknown village command 'wander'" -- "$binary" --village wander
  expect "app forget" 0 "Deleted the village's files" -- "$binary" --village forget
  check "app forget deleted the folder" '[ ! -e "$work/village" ]'
  unset AGENT_CRITTERS_VILLAGE_DIR
else
  echo "skip the app's village commands (run swift build first)"
fi

if [ -z "${CI:-}" ] && launchctl print "gui/$(id -u)" >/dev/null 2>&1; then
  expect "start" 0 "Started" -- "$cli" start
  expect "status running" 0 "build-8 is running \(PID [0-9]+" -- "$cli" status
  expect "restart" 0 "Restarted" -- "$cli" restart
  expect "stop" 0 "Stopped" -- "$cli" stop
  expect "status stopped" 3 "isn't running" -- "$cli" status
else
  echo "skip start, stop and status (CI, or no GUI launchd domain)"
fi

"$cli" config labels tag >/dev/null
expect "uninstall" 0 "Kept your settings" -- "$cli" uninstall
check "uninstall removed everything" '[ ! -e "$app" ] && [ ! -e "$plist" ] && [ ! -e "$HOME/.local/bin/agent-critters" ]'
check "uninstall kept settings" '[ "$(defaults read "$AGENT_CRITTERS_LABEL" labels)" = tag ]'
mkdir -p "$HOME/Library/Caches/$AGENT_CRITTERS_LABEL" && touch "$HOME/Library/Caches/$AGENT_CRITTERS_LABEL/Cache.db"
mkdir -p "$HOME/Library/Application Support/AgentCritters/village/days" && touch "$HOME/Library/Application Support/AgentCritters/village/days/2026-01-02.json"
expect "uninstall --purge" 0 "Deleted your settings, cache and village files" -- "$cli" uninstall --purge
check "purge deleted settings" '! defaults read "$AGENT_CRITTERS_LABEL" labels >/dev/null 2>&1'
check "purge deleted the prefs file" '[ ! -e "$real_prefs/$AGENT_CRITTERS_LABEL.plist" ]'
check "purge deleted the cache" '[ ! -e "$HOME/Library/Caches/$AGENT_CRITTERS_LABEL" ]'
check "purge deleted the village" '[ ! -e "$HOME/Library/Application Support/AgentCritters" ]'

if [ -n "${1:-}" ]; then
  zip=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
  expect "install the release zip" 0 "Installed build-" -- "$cli" install --zip "$zip" --no-start
  check "release app signature verifies" 'codesign --verify --strict "$app"'
  check "release app bundles the CLI" 'cmp -s "$app/Contents/Resources/agent-critters" "$cli"'
  check "release app has its resources" '[ -f "$app/Contents/Resources/AgentCritters_AgentCritters.bundle/Contents/Resources/critters.json" ]'
  "$cli" uninstall --purge >/dev/null
fi

if [ "$failures" = 0 ]; then echo "All CLI tests passed"; else echo "$failures CLI test(s) failed"; exit 1; fi
