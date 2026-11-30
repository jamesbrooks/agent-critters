# Desk Crabs

Pixel crabs that walk along the bottom of your Mac's desktop, one for each coding agent running in Rex. They sit above the wallpaper and behind every window, and clicks pass straight through them.

Each crab is labelled with its session title, agent, folder and Rex session. How it moves shows what the agent is doing:

| Agent state | Crab |
| --- | --- |
| Working | Marches along, snapping its claws |
| Done | Strolls, with a ✓ on its label |
| Waiting on you | Hops in place, with `?` for a question or `!` for permission |
| Idle | Dozes, faded, with `zzz` |
| Error | Shakes, with ✗ on its label |

Every crab also gets its own shape, colour, hat and way of walking, picked from its Rex pane ID so it looks the same after a restart. New crabs drop in from above, and a crab whose agent has gone digs itself into the ground.

Crabs appear on your portrait display, or on the main display if you don't have one.

## Requirements

- macOS 14 or later
- Xcode or the Command Line Tools (Swift 6)
- Rex, running

## Setup

```sh
git clone git@github.com:jamesbrooks/deskcrabs.git
cd deskcrabs
scripts/build-app.sh          # builds build/DeskCrabs.app
scripts/install-login.sh      # starts it now and at every login
```

To try it without starting at login, run `open build/DeskCrabs.app` instead, and quit it with `pkill DeskCrabs`.

If Rex is installed somewhere unusual, set `REX_BIN` to the path of its `rex` binary.

## Crab styles

There are five shapes: `classic`, `compact`, `handsUp`, `pebble` and `fiddler`. By default each crab gets one of them. To use only some, list them:

```sh
defaults write net.jamesbrooks.desk-crabs styles "compact,pebble"
defaults delete net.jamesbrooks.desk-crabs styles    # back to all five
```

Restart the app to apply it.

## Day to day

```sh
launchctl kickstart -k gui/$(id -u)/net.jamesbrooks.desk-crabs   # restart after a rebuild
launchctl bootout gui/$(id -u)/net.jamesbrooks.desk-crabs        # stop until next login
rm ~/Library/LaunchAgents/net.jamesbrooks.desk-crabs.plist       # after bootout, stops it starting at login
```

## Tests

```sh
swift test
```

## How it works

Every 2 seconds the app runs one `rex do` Lua script. The script lists each pane's foreground program, title and reported status, and the app keeps the panes running Claude Code, Codex, agy, Pi, OpenCode or another known agent CLI. Nothing leaves your Mac.
