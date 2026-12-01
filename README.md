# Agent Critters

Agent Critters puts a pixel critter on the bottom of your Mac's desktop for each coding agent you have running. Its label and the way it moves show what the agent is doing, and it sits behind your windows, so it never gets in the way.

![Crabs walking along the desktop with labels, one dropping in, two scuffling and one digging out](docs/hero.gif)

Each critter is labelled with its session title, agent, folder and context size. How it moves shows the agent's state:

- **Working:** marches along, waving its claws.
- **Done:** strolls, with a ✓ on its label.
- **Waiting on you:** hops in place, with `?` for a question or `!` for permission.
- **Idle:** dozes, faded, with `zzz`.
- **Error:** shakes, with ✗ on its label.

Every critter gets its own shape, colour, hat and pace, picked from its agent's ID, so it looks the same after a restart. By default it grows as its agent's context fills up. New critters drop in from above, and a critter whose agent has finished digs itself into the ground. Now and then two critters that meet will scuffle, wave or leapfrog, and one that's done may dance.

## Install

Needs macOS 14 or later.

The easiest way is to paste this into Claude Code or Codex. It installs the latest release, then walks you through picking critters, labels and the rest, one question at a time, while you watch your desktop change:

```text
Set up Agent Critters for me by following https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/SETUP.md
```

Or run the installer yourself:

```sh
curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash
```

Either way it installs the latest release to `~/Applications/AgentCritters.app`, starts it now and at every login, and adds the `agent-critters` command to `~/.local/bin`. Add `-s -- build-12` after `bash` to install a particular build. The app isn't notarized yet, so the installer removes macOS's quarantine flag from the app it installs and says so.

Rex is optional. Without it, the app finds Claude Code and Codex sessions itself. With it, labels get pane titles and better states, and agents only Rex can see (agy, Pi, OpenCode and others) get critters too.

### The agent-critters command

```sh
agent-critters update                  # get the latest release (does nothing if you have it)
agent-critters version                 # installed build and latest release
agent-critters status                  # running? PID, CPU, install path
agent-critters config                  # every setting, its value and what it accepts
agent-critters config labels bubble    # change one; the app picks it up within seconds
agent-critters config --reset labels   # back to the default
agent-critters restart | stop | start
agent-critters uninstall               # add --purge to delete your settings too
```

### Updates

When a newer release is out, a frog floating under a balloon turns up in the bottom-right corner of your main display, saying which build it is and to run `agent-critters update`. Other critters keep out of its corner, and it's gone once you've updated. To have the app install new releases itself, turn on `autoUpdate`:

```sh
agent-critters config autoUpdate true
```

### Build from source

Needs Xcode or the Command Line Tools (Swift 6).

```sh
git clone git@github.com:jamesbrooks/agent-critters.git
cd agent-critters
scripts/build-app.sh          # builds build/AgentCritters.app
scripts/install-login.sh      # starts that build now and at every login, and installs agent-critters
```

To try it without starting at login, run `open build/AgentCritters.app` instead, and quit it with `pkill AgentCritters`. After a rebuild, `agent-critters restart` picks it up. If Rex is installed somewhere unusual, set `REX_BIN` to the path of its `rex` binary (`CLAUDE_BIN` and `CODEX_BIN` work the same way).

## Critters

There are 25 critters. Each one has a name and an id. Use the id or its group in the `critters` setting.

![All 25 critters walking, cycling through working, done, waiting and idle, with their names and ids](docs/critters.gif)

The groups are `crab` (or `crabs`), `sea`, `land`, `sky`, `fantasy`, `bot` and `snack`. Critters live in `Sources/AgentCritters/Resources/critters.json`.

## Settings, shown

Every setting is changed with `defaults write` and applies within a couple of seconds, with no restart. `defaults delete net.jamesbrooks.agent-critters <key>` puts one back to its default. All the details are in the [settings reference](#settings-reference) below.

You can also try settings in the studio page, `docs/studio.html`. See `docs/render/README.md` for how to open it.

### labels

Six label styles. `pill` is the default.

```sh
defaults write net.jamesbrooks.agent-critters labels pill
```
![pill labels](docs/labels-pill.gif)

```sh
defaults write net.jamesbrooks.agent-critters labels minimal
```
![minimal labels](docs/labels-minimal.gif)

```sh
defaults write net.jamesbrooks.agent-critters labels bubble
```
![bubble labels](docs/labels-bubble.gif)

```sh
defaults write net.jamesbrooks.agent-critters labels sign
```
![sign labels](docs/labels-sign.gif)

```sh
defaults write net.jamesbrooks.agent-critters labels tag
```
![tag labels](docs/labels-tag.gif)

```sh
defaults write net.jamesbrooks.agent-critters labels none
```
![no labels](docs/labels-none.gif)

### labelTokens

Shows the agent's context size at the end of the label's detail line. On by default.

```sh
defaults write net.jamesbrooks.agent-critters labelTokens -bool false
```
![labelTokens true and false](docs/label-tokens.gif)

### activity

Adds a short line saying what the agent is doing now. `pill` and `bubble` show it between the title and the detail line, `minimal` and `sign` show it under the title, and `tag` leaves it out. It's off by default. `rules` works it out on your Mac. `model` and `auto` can ask the agent's own provider for a summary, which sends a short excerpt of recent activity off your Mac, so they're opt-in.

```sh
defaults write net.jamesbrooks.agent-critters activity rules
```
![The activity line in pill, minimal and sign labels](docs/activity.gif)

### size

How big each critter is. `context`, the default, grows a critter with its agent's context, up to double size at 200k tokens.

```sh
defaults write net.jamesbrooks.agent-critters size context
```
![size context](docs/size-context.gif)

`random` gives each critter its own size between normal and double, which stays the same for that agent.

```sh
defaults write net.jamesbrooks.agent-critters size random
```
![size random](docs/size-random.gif)

`fixed` makes them all the same size.

```sh
defaults write net.jamesbrooks.agent-critters size fixed
```
![size fixed](docs/size-fixed.gif)

### interactions

Which things critters do when they meet. All four are on by default. Each of these shows one on its own.

```sh
defaults write net.jamesbrooks.agent-critters interactions scuffle
```
![scuffle](docs/interactions-scuffle.gif)

```sh
defaults write net.jamesbrooks.agent-critters interactions wave
```
![wave](docs/interactions-wave.gif)

```sh
defaults write net.jamesbrooks.agent-critters interactions leapfrog
```
![leapfrog](docs/interactions-leapfrog.gif)

`dance` is solo: a critter whose agent is done hops side to side.

```sh
defaults write net.jamesbrooks.agent-critters interactions dance
```
![dance](docs/interactions-dance.gif)

```sh
defaults write net.jamesbrooks.agent-critters interactions none
```
![no interactions: they walk past each other](docs/interactions-none.gif)

### interactionInterval

The shortest gap, in seconds, between interactions on a display. The default is 20. This clip runs at four times normal speed.

```sh
defaults write net.jamesbrooks.agent-critters interactionInterval 5
```
![interactionInterval 5 and 60](docs/interaction-interval.gif)

### arrivals

New critters drop in and leaving ones dig out. Set it to `false` to fade them in and out instead.

```sh
defaults write net.jamesbrooks.agent-critters arrivals -bool false
```
![arrivals true and false](docs/arrivals.gif)

### scale

Points per pixel, from 2 to 5. The default is 3. Shown here with `size fixed`.

```sh
defaults write net.jamesbrooks.agent-critters scale 4
```
![scale 2 to 5](docs/scale.gif)

### speed

Multiplies every critter's walking speed, from 0.25 to 4.

```sh
defaults write net.jamesbrooks.agent-critters speed 2
```
![speed 0.5, 1 and 2](docs/speed.gif)

### sizeSpeed

By default a bigger critter walks slower: one at double size walks at half speed. Set it to `false` and every size walks at the same pace.

```sh
defaults write net.jamesbrooks.agent-critters sizeSpeed -bool false
```
![sizeSpeed true and false](docs/size-speed.gif)

### critters

Which critters to use: `crabs` by default, a group such as `sea`, `all`, or a comma list of ids and groups. Shown here with `labels none`.

```sh
defaults write net.jamesbrooks.agent-critters critters sea
defaults write net.jamesbrooks.agent-critters critters all
defaults write net.jamesbrooks.agent-critters critters "crabs,frog,owl"
```
![critters crabs, sea and all](docs/critters-setting.gif)

### displays and spread

`displays` picks the screens: `main` (the default), `portrait`, or `all`. With more than one screen, `spread mirror` puts every critter on each screen, and `spread split` gives each critter one screen.

```sh
defaults write net.jamesbrooks.agent-critters displays all
defaults write net.jamesbrooks.agent-critters spread split
```
![Two screens: mirror shows every critter on both, split shares them out](docs/displays.gif)

## Settings reference

This section is written so a person or an AI agent can change settings without guessing.

**Where settings live.** All settings are in the macOS user defaults domain `net.jamesbrooks.agent-critters`. The app reads them in `Sources/AgentCritters/Settings.swift`, on every poll (every `pollInterval` seconds, 2 by default), and applies changes live with no restart. Changing `displays`, `spread` or `scale` rebuilds the app's windows, which takes a moment.

**Two ways to set them.** The `agent-critters` command checks the value for you. `defaults` always works, and does the same thing.

```sh
agent-critters config                       # list the current settings
agent-critters config labels bubble         # set one
agent-critters config --reset labels        # put one back to its default
agent-critters config --reset               # put them all back

defaults read net.jamesbrooks.agent-critters                 # list the keys you've set (missing keys use their default)
defaults read net.jamesbrooks.agent-critters labels          # read one; "does not exist" means it's at its default
defaults write net.jamesbrooks.agent-critters labels bubble  # set one
defaults delete net.jamesbrooks.agent-critters labels        # put one back to its default
defaults delete net.jamesbrooks.agent-critters               # put them all back
```

**Bad values.** A value of the wrong type, out of range or not in the list is ignored, and the default is used instead. Nothing is clamped: `scale 9` gives scale 3, not 5. For true/false settings, `true`, `yes` and `1` mean true and `false`, `no` and `0` mean false. Anything else uses the default. Values are trimmed and not case sensitive.

**Types.** Write true/false settings with `-bool true` or `-bool false`. Numbers and words can be written plainly, as in `defaults write net.jamesbrooks.agent-critters scale 4`.

### displays

- Type: word. Default: `main`.
- Values: `main` (the main display), `portrait` (the first portrait display, or the main display if there isn't one), `all` (every display).
- Example: `defaults write net.jamesbrooks.agent-critters displays all`, or `agent-critters config displays all`.

### spread

- Type: word. Default: `mirror`.
- Values: `mirror` (every display shows every critter), `split` (each critter lives on one display, picked from its agent's ID so it stays put).
- Only matters with more than one display.
- Example: `defaults write net.jamesbrooks.agent-critters spread split`, or `agent-critters config spread split`.

### critters

- Type: comma list of words. Default: `crabs`.
- Values: `all`, or any mix of critter ids and group names. Groups can be singular or plural (`crab` or `crabs`).
- Ids: `classic`, `compact`, `handsUp`, `pebble`, `fiddler` (crab), `octopus`, `pufferfish`, `jellyfish`, `hermit` (sea), `frog`, `snail`, `beetle`, `hedgehog`, `cat` (land), `owl`, `bee`, `bat` (sky), `ghost`, `slime`, `dragon`, `mushroom` (fantasy), `robot`, `rover` (bot), `toast`, `sushi` (snack).
- Each agent's critter is picked from the chosen set by its ID, so it stays the same.
- Bad value: names it doesn't know are skipped. If none are left, it uses the crabs.
- Example: `defaults write net.jamesbrooks.agent-critters critters "crabs,frog,sea"`, or `agent-critters config critters crabs,frog,sea`.

### labels

- Type: word. Default: `pill`.
- Values: `pill` (dark rounded box, title and detail line), `minimal` (title only, white with a shadow), `bubble` (white speech bubble with the detail line), `sign` (parchment sign on a stick, title only), `tag` (chip in the critter's colour, title only), `none` (no labels; the idle `zzz` stays).
- Example: `defaults write net.jamesbrooks.agent-critters labels bubble`, or `agent-critters config labels bubble`.

### labelTokens

- Type: true/false. Default: `true`.
- `true` ends the detail line with the context size, such as `Claude · api · main · 142k`. It's left off while the size isn't known. Only styles with a detail line (`pill`, `bubble`) show it.
- Example: `defaults write net.jamesbrooks.agent-critters labelTokens -bool false`, or `agent-critters config labelTokens false`.

### activity

- Type: word. Default: `off`.
- Values: `off` (no activity line), `rules` (worked out on your Mac from the agent's recent activity), `model` (a short summary from a model), `auto` (lets the app choose between rules and model summaries).
- `model` and `auto` send an excerpt of about 1 KB of recent activity to the agent's own provider: Claude Code sessions use `claude -p` with Haiku, Codex sessions use `codex exec`. Choose them only if that's fine for your work.
- Shown in `pill` and `bubble` as a middle line, and in `minimal` and `sign` under the title. `tag` doesn't show it.
- Example: `defaults write net.jamesbrooks.agent-critters activity rules`, or `agent-critters config activity rules`.

### activityModel

- Type: word. Default: `same`.
- Values: `same` (each agent's own provider), `claude`, `codex`.
- Only used when `activity` is `model` or `auto`.
- Example: `defaults write net.jamesbrooks.agent-critters activityModel claude`, or `agent-critters config activityModel claude`.

### activityInterval

- Type: number, in seconds. Default: `300`. Range: 60 to 3600.
- How often, at most, a model summary is made for one agent.
- Example: `defaults write net.jamesbrooks.agent-critters activityInterval 600`, or `agent-critters config activityInterval 600`.

### activityWords

- Type: whole number. Default: `5`. Range: 2 to 8.
- The most words in an activity line.
- Example: `defaults write net.jamesbrooks.agent-critters activityWords 4`, or `agent-critters config activityWords 4`.

### labelFocus

- Type: one of `title`, `activity`. Default: `title`.
- Which line leads the label. `title` shows the session title in bold with the activity as a small line under it. `activity` puts what the agent is doing now in bold on top, with the title smaller under it. Every label keeps the same layout, so a critter with no activity shows just its title in the same small style, with no bold line. The one-line `tag` style shows the activity instead of the title when there is one.
- Example: `defaults write net.jamesbrooks.agent-critters labelFocus activity`, or `agent-critters config labelFocus activity`.

### size

- Type: word. Default: `context`.
- Values: `context` (grows with the agent's context: normal size at 0 tokens, double at `sizeTokens` and above), `random` (a size between normal and double, fixed per agent), `fixed` (all normal size).
- A critter's pixel size is `scale` times its size factor, rounded to the nearest 0.5 pt. When it changes, the critter does a small squash and a puff of dust.
- Example: `defaults write net.jamesbrooks.agent-critters size random`, or `agent-critters config size random`.

### sizeTokens

- Type: whole number. Default: `200000`. Range: 10000 to 2000000.
- The context size, in tokens, at which a critter reaches double size with `size context`.
- Example: `defaults write net.jamesbrooks.agent-critters sizeTokens 400000`, or `agent-critters config sizeTokens 400000`.

### interactions

- Type: comma list of words. Default: `scuffle,wave,leapfrog,dance`.
- Values: any of `scuffle`, `wave`, `leapfrog`, `dance`, or just `none`.
- `scuffle`, `wave` and `leapfrog` happen when two walking critters meet. `dance` is a critter whose agent is done, on its own.
- At most one interaction per display every `interactionInterval` seconds, and none in the first 10 seconds after the app starts.
- Bad value: names it doesn't know are skipped. If none are left, all four are used.
- Example: `defaults write net.jamesbrooks.agent-critters interactions "wave,dance"`, or `agent-critters config interactions wave,dance`.

### interactionInterval

- Type: number, in seconds. Default: `20`. Range: 5 to 3600.
- The shortest gap between interactions on one display.
- Example: `defaults write net.jamesbrooks.agent-critters interactionInterval 60`, or `agent-critters config interactionInterval 60`.

### scale

- Type: number, in points per pixel. Default: `3`. Range: 2 to 5.
- Rounded to a whole number so the pixels stay crisp.
- Example: `defaults write net.jamesbrooks.agent-critters scale 4`, or `agent-critters config scale 4`.

### speed

- Type: number. Default: `1`. Range: 0.25 to 4.
- Multiplies every critter's walking speed.
- Example: `defaults write net.jamesbrooks.agent-critters speed 0.5`, or `agent-critters config speed 0.5`.

### sizeSpeed

- Type: true/false. Default: `true`.
- `true`: bigger critters walk slower, so one at double size walks at half speed. `false`: every size walks at the same pace.
- Walking speed is 42 pt/s when working and 12 pt/s when done, times the critter's own pace, times `(scale / 3) × (sizeSpeed ? scale / pixelSize : 1) × speed`. See `Sources/AgentCritters/Pace.swift`.
- Example: `defaults write net.jamesbrooks.agent-critters sizeSpeed -bool false`, or `agent-critters config sizeSpeed false`.

### pollInterval

- Type: number, in seconds. Default: `2`. Range: 1 to 30.
- How often the app looks for agents and re-reads settings, so it's also how long a change takes to show.
- Example: `defaults write net.jamesbrooks.agent-critters pollInterval 5`, or `agent-critters config pollInterval 5`.

### fps

- Type: whole number. Default: `30`. Range: 10 to 120.
- Frames per second while something moves. When nothing moves the app stops drawing. 60 is a little smoother and costs about a quarter of a percent more CPU.
- Example: `defaults write net.jamesbrooks.agent-critters fps 60`, or `agent-critters config fps 60`.

### arrivals

- Type: true/false. Default: `true`.
- `true`: new critters drop in and leaving ones dig into the ground. `false`: they fade in and out.
- Example: `defaults write net.jamesbrooks.agent-critters arrivals -bool false`, or `agent-critters config arrivals false`.

### autoUpdate

- Type: true/false. Default: `false`.
- `false`: when a newer release is out, the update frog shows the command to run. `true`: the app runs `agent-critters update` itself as soon as it sees a newer release, and the frog says it's updating until the new build starts. If an update fails, it doesn't retry that release until the app restarts, and the frog goes back to showing the command. The output goes to `~/Library/Logs/AgentCritters/update.log`.
- Only installed releases check for updates. Builds from source never show the frog.
- Example: `defaults write net.jamesbrooks.agent-critters autoUpdate -bool true`, or `agent-critters config autoUpdate true`.

## How it works

Every `pollInterval` seconds the app looks for agents and merges them into one list:

- Claude Code sessions from `~/.claude/sessions/<pid>.json` (and `$CLAUDE_CONFIG_DIR/sessions`), kept only while that process is running. Titles and context sizes come from the session's transcript.
- Codex sessions from running `codex` processes and its state database (`~/.codex/state_<n>.sqlite`, or under `$CODEX_HOME`), with context sizes from their rollouts.
- Rex, if it's running. One `rex do` script lists each pane's program and process ID, title and status. A pane whose process ID matches a session found above adds its title, state and Rex session to that agent, so each agent shows once and keeps the same critter whether Rex is running or not. Panes running agy, Pi, OpenCode or another known agent CLI get their own critters.

Installed releases also ask GitHub's API for the latest release when they start and every 6 hours after that, to show the update frog. That request sends nothing about you or your agents. Apart from that check, nothing leaves your Mac unless you set `activity` to `model` or `auto`.

## Tests

```sh
swift test
```

## Uninstall

```sh
agent-critters uninstall           # removes the app and the login item, keeps your settings
agent-critters uninstall --purge   # also deletes your settings
```

If you built from source and never installed the command: `launchctl bootout gui/$(id -u)/net.jamesbrooks.agent-critters`, delete `~/Library/LaunchAgents/net.jamesbrooks.agent-critters.plist`, then the folder.

## Releasing

Releases are cut from `main` by pushing a tag named `build-N`, where N is the next whole number after the latest `build-*` tag (build-1, build-2, and so on). GitHub Actions runs the tests, builds a universal app with `CFBundleVersion` N, and publishes a GitHub Release with `AgentCritters.zip` and its SHA-256. Users get it with `agent-critters update`, or automatically with `autoUpdate` on. Running apps notice the new release within 6 hours and show the update frog.

To tag the tip of `main` with the next number and push it:

```sh
git fetch origin main --tags && n=$(( $(git tag -l 'build-*' | sed 's/^build-//' | sort -n | tail -n 1) + 1 )) && git tag "build-$n" origin/main && git push origin "build-$n"
```

The release workflow refuses tags that aren't `build-<integer>` or that aren't on `main`. Watch it with `gh run watch`. To redo a failed release, delete it with `gh release delete build-N --cleanup-tag` and push the tag again.

## Updating the docs

The GIFs in `docs/` are drawn by a small render rig that uses the app's own `critters.json`. Run `docs/render/render.sh` from the repo to make them again. See `docs/render/README.md`.
