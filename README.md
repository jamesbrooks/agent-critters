# Agent Critters

Pixel crabs that walk along the bottom of your Mac's desktop, one for each coding agent running on it. They sit above the wallpaper and behind every window, and clicks pass straight through them.

Each crab is labelled with its session title, agent and folder, plus its Rex session when it runs in Rex. How it moves shows what the agent is doing:

| Agent state | Crab |
| --- | --- |
| Working | Marches along, snapping its claws |
| Done | Strolls, with a ✓ on its label |
| Waiting on you | Hops in place, with `?` for a question or `!` for permission |
| Idle | Dozes, faded, with `zzz` |
| Error | Shakes, with ✗ on its label |

Every crab also gets its own shape, colour, hat and way of walking, picked from its agent's ID so it looks the same after a restart. New crabs drop in from above, and a crab whose agent has gone digs itself into the ground. Now and then two crabs that meet will scuffle, wave or leapfrog, and a crab that's done may dance.

## Requirements

- macOS 14 or later
- Xcode or the Command Line Tools (Swift 6)
- Rex is optional: it adds agents other than Claude Code and Codex, plus pane titles and states

## Setup

```sh
git clone git@github.com:jamesbrooks/agent-critters.git
cd agent-critters
scripts/build-app.sh          # builds build/AgentCritters.app
scripts/install-login.sh      # starts it now and at every login
```

To try it without starting at login, run `open build/AgentCritters.app` instead, and quit it with `pkill AgentCritters`.

If Rex is installed somewhere unusual, set `REX_BIN` to the path of its `rex` binary.

## Settings

Change settings with `defaults write`. The app picks them up within a poll, with no restart.

```sh
defaults write net.jamesbrooks.agent-critters labels bubble
defaults delete net.jamesbrooks.agent-critters labels      # back to the default
```

| Key | Default | Values |
| --- | --- | --- |
| `displays` | `main` | `main`, `portrait` (the main display if there's no portrait one), `all` |
| `spread` | `mirror` | `mirror` shows every crab on every display, `split` gives each crab one display |
| `critters` | `crabs` | `all`, or a comma list of critter ids and groups, such as `crabs,frog,sea` |
| `labels` | `pill` | `pill`, `minimal`, `bubble`, `sign`, `tag`, `none` |
| `interactions` | `scuffle,wave,leapfrog,dance` | a comma list, or `none` |
| `interactionInterval` | `20` | seconds between interactions on a display, 5 to 3600 |
| `scale` | `3` | points per pixel, 2 to 5 |
| `size` | `context` | `context` grows a critter with its agent's context, up to double size at `sizeTokens`; `random`; `fixed` |
| `sizeTokens` | `200000` | tokens for double size with `size context`, 10000 to 2000000 |
| `labelTokens` | `true` | `false` leaves the context size off the label's detail line |
| `speed` | `1` | Walking speed multiplier, `0.25` to `4` |
| `sizeSpeed` | `true` | Smaller critters walk faster (a double-size one at half speed). `false` gives every size the same pace |
| `pollInterval` | `2` | seconds between checks for agents, 1 to 30 |
| `fps` | `30` | frames per second while critters move, 10 to 120 |
| `arrivals` | `true` | `false` fades crabs in and out instead of dropping and digging |

Critters live in `Sources/AgentCritters/Resources/critters.json`. The groups are `crab`, `sea`, `land`, `sky`, `fantasy`, `bot` and `snack`.

## Day to day

```sh
launchctl kickstart -k gui/$(id -u)/net.jamesbrooks.agent-critters   # restart after a rebuild
launchctl bootout gui/$(id -u)/net.jamesbrooks.agent-critters        # stop until next login
rm ~/Library/LaunchAgents/net.jamesbrooks.agent-critters.plist       # after bootout, stops it starting at login
```

## Tests

```sh
swift test
```

## How it works

Every 2 seconds the app looks for agents in two places and merges them into one list:

- Claude Code sessions from `~/.claude/sessions/<pid>.json` (and `$CLAUDE_CONFIG_DIR/sessions`), kept only while that process is still running. Titles and context sizes come from the session's transcript.
- Codex sessions from running `codex` processes and its state database (`~/.codex/state_<n>.sqlite`, or under `$CODEX_HOME`), with context sizes from their rollouts.

If Rex is running, the app also runs one `rex do` Lua script that lists each pane's foreground program and PID, title and reported status. A pane whose PID matches a session found above adds its title, state and Rex session to it, so each agent shows once. Panes running agy, Pi, OpenCode or another known agent CLI are added too. Nothing leaves your Mac.
