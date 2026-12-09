# Settings

Every Agent Critters setting, its values and its default. It's written so a person or an AI agent can change settings without guessing. To see them in action, try them on the [Agent Critters site](https://jamesbrooks.github.io/agent-critters/#settings).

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

## displays

- Type: word. Default: `main`.
- Values: `main` (the main display), `portrait` (every portrait display, or the main display if there isn't one), `all` (every display).
- Example: `defaults write net.jamesbrooks.agent-critters displays all`, or `agent-critters config displays all`.

## spread

- Type: word. Default: `mirror`.
- Values: `mirror` (every display shows every critter), `split` (each critter lives on one display, picked from its agent's ID so it stays put).
- In `village` mode the village follows it: `mirror` puts the whole village on every display, and `split` keeps it on one display (see `villageDisplay`) with its outskirts on the others.
- Only matters with more than one display.
- Example: `defaults write net.jamesbrooks.agent-critters spread split`, or `agent-critters config spread split`.

## critters

- Type: comma list of words. Default: `crabs`.
- Values: `all`, or any mix of critter ids and group names. Groups can be singular or plural (`crab` or `crabs`).
- Ids: `classic`, `compact`, `handsUp`, `pebble`, `fiddler` (crab), `octopus`, `pufferfish`, `jellyfish`, `hermit`, `turtle`, `penguin` (sea), `frog`, `snail`, `beetle`, `hedgehog`, `cat`, `bunny`, `fox` (land), `owl`, `bee`, `bat` (sky), `ghost`, `slime`, `dragon`, `mushroom`, `unicorn` (fantasy), `robot`, `rover` (bot), `toast`, `sushi`, `donut`, `onigiri` (snack), `maltese`, `scottie`, `dachshund`, `corgi`, `pug`, `dalmatian`, `poodle`, `shiba`, `beagle`, `husky`, `golden`, `frenchie` (dog).
- Critters and groups from your [critter packs](CUSTOM-CRITTERS.md) work here too. `agent-critters critters` lists everything you can use.
- Each agent's critter is picked from the chosen set by its ID, so it stays the same.
- To build a mix by clicking, use the [critter gallery on the site](https://jamesbrooks.github.io/agent-critters/#critters). It gives you the command.
- Bad value: names it doesn't know are skipped. If none are left, it uses the crabs.
- Example: `defaults write net.jamesbrooks.agent-critters critters "crabs,frog,sea"`, or `agent-critters config critters crabs,frog,sea`.

## labels

- Type: word. Default: `hush`.
- Values: `hush` (light see-through plate, title and detail line), `pill` (dark rounded box, title and detail line), `minimal` (title only, white with a shadow), `bubble` (white speech bubble with the detail line), `sign` (parchment sign on a stick, title only), `tag` (chip in the critter's colour, title only), `attention` (plain text with the detail line, turning into a card when the agent is waiting or has failed), `pixel` (notched plate with a pixel font and the detail line), `none` (no labels; the idle `zzz` stays).
- `hush`, `attention` and `pixel` fade the label of an idle agent along with its critter.
- Example: `defaults write net.jamesbrooks.agent-critters labels bubble`, or `agent-critters config labels bubble`.

## labelMarks

- Type: one of `glyph`, `dot`. Default: `glyph`.
- How a label shows a done, waiting or failed agent. `glyph` puts ✓, `?`, `!`, 🔑 or ✗ before the title (`pixel` draws its own pixel icons). `dot` puts a small dot there instead: green for done, amber for waiting, red for failed. A working or idle agent has no mark.
- Example: `defaults write net.jamesbrooks.agent-critters labelMarks dot`, or `agent-critters config labelMarks dot`.

## labelTokens

- Type: true/false. Default: `true`.
- `true` ends the detail line with the context size, such as `Claude · api · main · 142k`. It's left off while the size isn't known. Only styles with a detail line (`hush`, `pill`, `bubble`, `attention`, `pixel`) show it.
- Example: `defaults write net.jamesbrooks.agent-critters labelTokens -bool false`, or `agent-critters config labelTokens false`.

## activity

- Type: word. Default: `off`.
- Values: `off` (no activity line), `rules` (worked out on your Mac from the agent's recent activity), `model` (a short summary from a model), `auto` (lets the app choose between rules and model summaries).
- `model` and `auto` send an excerpt of about 1 KB of recent activity to the agent's own provider: Claude Code sessions use `claude -p` with Haiku, Codex sessions use `codex exec`. Choose them only if that's fine for your work.
- Shown in `hush`, `pill`, `bubble`, `attention` and `pixel` as a middle line, and in `minimal` and `sign` under the title. `tag` doesn't show it.
- Example: `defaults write net.jamesbrooks.agent-critters activity rules`, or `agent-critters config activity rules`.

## activityModel

- Type: word. Default: `same`.
- Values: `same` (each agent's own provider), `claude`, `codex`.
- Only used when `activity` is `model` or `auto`.
- Example: `defaults write net.jamesbrooks.agent-critters activityModel claude`, or `agent-critters config activityModel claude`.

## activityInterval

- Type: number, in seconds. Default: `300`. Range: 60 to 3600.
- How often, at most, a model summary is made for one agent.
- Example: `defaults write net.jamesbrooks.agent-critters activityInterval 600`, or `agent-critters config activityInterval 600`.

## activityWords

- Type: whole number. Default: `5`. Range: 2 to 8.
- The most words in an activity line.
- Example: `defaults write net.jamesbrooks.agent-critters activityWords 4`, or `agent-critters config activityWords 4`.

## labelFocus

- Type: one of `title`, `activity`. Default: `title`.
- Which line leads the label. `title` shows the session title in bold with the activity as a small line under it. `activity` puts what the agent is doing now in bold on top, with the title smaller under it. Every label keeps the same layout, so a critter with no activity shows just its title in the same small style, with no bold line. The one-line `tag` style shows the activity instead of the title when there is one.
- Example: `defaults write net.jamesbrooks.agent-critters labelFocus activity`, or `agent-critters config labelFocus activity`.

## size

- Type: word. Default: `context`.
- Values: `context` (grows with the agent's context: normal size at 0 tokens, double at `sizeTokens` and above), `random` (a size between normal and double, fixed per agent), `fixed` (all normal size).
- A critter's pixel size is `scale` times its size factor, rounded to the nearest 0.5 pt. When it changes, the critter does a small squash and a puff of dust.
- Example: `defaults write net.jamesbrooks.agent-critters size random`, or `agent-critters config size random`.

## sizeTokens

- Type: whole number. Default: `200000`. Range: 10000 to 2000000.
- The context size, in tokens, at which a critter reaches double size with `size context`.
- Example: `defaults write net.jamesbrooks.agent-critters sizeTokens 400000`, or `agent-critters config sizeTokens 400000`.

## interactions

- Type: comma list of words. Default: `scuffle,wave,leapfrog,dance`.
- Values: any of `scuffle`, `wave`, `leapfrog`, `dance`, or just `none`.
- `scuffle`, `wave` and `leapfrog` happen when two walking critters meet. `dance` is a critter whose agent is done, on its own.
- At most one interaction per display every `interactionInterval` seconds, and none in the first 10 seconds after the app starts.
- Bad value: names it doesn't know are skipped. If none are left, all four are used.
- Example: `defaults write net.jamesbrooks.agent-critters interactions "wave,dance"`, or `agent-critters config interactions wave,dance`.

## interactionInterval

- Type: number, in seconds. Default: `20`. Range: 5 to 3600.
- The shortest gap between interactions on one display.
- Example: `defaults write net.jamesbrooks.agent-critters interactionInterval 60`, or `agent-critters config interactionInterval 60`.

## scale

- Type: number, in points per pixel. Default: `3`. Range: 2 to 5.
- Rounded to a whole number so the pixels stay crisp.
- Example: `defaults write net.jamesbrooks.agent-critters scale 4`, or `agent-critters config scale 4`.

## speed

- Type: number. Default: `1`. Range: 0.25 to 4.
- Multiplies every critter's walking speed.
- Example: `defaults write net.jamesbrooks.agent-critters speed 0.5`, or `agent-critters config speed 0.5`.

## sizeSpeed

- Type: true/false. Default: `true`.
- `true`: bigger critters walk slower, so one at double size walks at half speed. `false`: every size walks at the same pace.
- Walking speed is 42 pt/s when working and 12 pt/s when done, times the critter's own pace, times `(scale / 3) × (sizeSpeed ? scale / pixelSize : 1) × speed`. See `Sources/AgentCritters/Pace.swift`.
- Example: `defaults write net.jamesbrooks.agent-critters sizeSpeed -bool false`, or `agent-critters config sizeSpeed false`.

## elbowRoom

- Type: number. Default: `0.3`. Range: 0 to 1.
- How much critters prefer a bit of space. A critter walking towards others now and then turns early, one with a crowd behind it sometimes skips a turn, and a new arrival tries a few landing spots and keeps the quietest. It's a nudge, not a rule, so they still wander and bunch up at times. `0` leaves spacing to chance.
- Critters still meet often enough for interactions, which are limited by `interactionInterval` anyway. See `Sources/AgentCritters/Crowding.swift`.
- Example: `defaults write net.jamesbrooks.agent-critters elbowRoom 0.6`, or `agent-critters config elbowRoom 0.6`.

## pollInterval

- Type: number, in seconds. Default: `2`. Range: 1 to 30.
- How often the app looks for agents and re-reads settings, so it's also how long a change takes to show.
- Example: `defaults write net.jamesbrooks.agent-critters pollInterval 5`, or `agent-critters config pollInterval 5`.

## fps

- Type: whole number. Default: `30`. Range: 10 to 120.
- Frames per second while something moves. When nothing moves the app stops drawing. 60 is a little smoother and costs about a quarter of a percent more CPU.
- Example: `defaults write net.jamesbrooks.agent-critters fps 60`, or `agent-critters config fps 60`.

## arrivals

- Type: true/false. Default: `true`.
- `true`: new critters drop in and leaving ones dig into the ground. `false`: they fade in and out.
- Example: `defaults write net.jamesbrooks.agent-critters arrivals -bool false`, or `agent-critters config arrivals false`.

## autoUpdate

- Type: true/false. Default: `false`.
- `false`: when a newer release is out, the update frog shows the command to run. `true`: the app runs `agent-critters update` itself as soon as it sees a newer release, and the frog says it's updating until the new build starts. If an update fails, it doesn't retry that release until the app restarts, and the frog goes back to showing the command. The output goes to `~/Library/Logs/AgentCritters/update.log`.
- Only installed releases check for updates. Builds from source never show the frog.
- With critters on several displays, the frog shows on the main one.
- Example: `defaults write net.jamesbrooks.agent-critters autoUpdate -bool true`, or `agent-critters config autoUpdate true`.

## mode

- Type: word. Default: `simple`.
- Values: `simple` (the critters on their strip, as always), `village` (adds Critter Village: a small village behind the critters that grows from the day's work, plus a few extra signals on the critters). See [VILLAGE.md](VILLAGE.md).
- Example: `defaults write net.jamesbrooks.agent-critters mode village`, or `agent-critters config mode village`.

## villageDayEnd

- Type: whole number. Default: `4`. Range: 0 to 12.
- The hour (local time) when the village's day ends and a new one starts, so late nights count towards the day before. Only matters in `village` mode.
- Example: `defaults write net.jamesbrooks.agent-critters villageDayEnd 5`, or `agent-critters config villageDayEnd 5`.

## villageKey

- Type: shortcut. Default: `ctrl+opt+v`.
- Values: modifiers joined with `+` (`ctrl`, `opt`, `cmd`, `shift`; at least one of the first three) and then a letter, digit, `space` or `f13` to `f15`, or `none` for no shortcut.
- Opens and closes the village peek, which slides up above the Dock with the day's details. Only in `village` mode. It's a plain global shortcut, so it needs no Accessibility permission.
- Example: `defaults write net.jamesbrooks.agent-critters villageKey "ctrl+opt+p"`, or `agent-critters config villageKey ctrl+opt+p`.

## villageDisplay

- Type: word. Default: `main`.
- Values: `main` (the main display), `widest` (the widest display with a strip).
- Which display holds the village when `spread` is `split` and more than one display has a strip. The others show its outskirts: a road from the side nearest the village, its farm fields and a signpost pointing home. With `spread mirror` every display has the village, and this picks the one the peek opens on. Only in `village` mode.
- Example: `defaults write net.jamesbrooks.agent-critters villageDisplay widest`, or `agent-critters config villageDisplay widest`.

## villageExtras

- Type: true/false. Default: `false`.
- `false`: the village stays subtle. `true`: adds ducklings trailing an agent for each running subagent, stones flying to the store when tests pass, and yesterday's postcard sliding away each morning (the postcard PNG is saved either way). Test weather, campfires, same-file scuffles, the catch-up replay and the lamp flying in on a commit always show. Only in `village` mode.
- Example: `defaults write net.jamesbrooks.agent-critters villageExtras -bool true`, or `agent-critters config villageExtras true`.
