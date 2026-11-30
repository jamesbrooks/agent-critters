# Desk Crabs

Pixel crabs that walk along the bottom of your portrait display (or the main display if there is none), one per coding agent running in Rex. They sit just above the wallpaper, behind all windows, and ignore the mouse.

Each crab gets its own colour, hat and walk (shy, wanderer, sightseer, hopper or zoomer), worked out from its pane ID so it stays the same across restarts.

Every 2 seconds the app asks the local Rex server (one `rex do` Lua call) for panes running Claude, Codex, agy, Pi or OpenCode, with each pane's title and reported state.

| State | Crab |
| --- | --- |
| working | marches, claws snapping |
| done | strolls, ✓ on its label |
| blocked | hops in place, `?` for a question, `!` for permission |
| idle | dozes, faded, with `zzz` |
| error | shakes, ✗ on its label |

## Build and run

```sh
scripts/build-app.sh
open build/DeskCrabs.app
```

Quit with `pkill DeskCrabs`. If Rex isn't where the app expects, set `REX_BIN`.
