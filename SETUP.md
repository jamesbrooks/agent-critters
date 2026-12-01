# Set up Agent Critters with the user

You're an AI coding agent (Claude Code, Codex or similar). Your job is to install Agent Critters on this Mac and then help the user pick their setup, one question at a time, while they watch the critters change on their desktop.

Agent Critters is a macOS app that puts a pixel critter on the bottom of the desktop for each coding agent that's running. You're a coding agent, so you'll get a critter of your own once it's running. Use that: it's the easiest way for the user to see each change.

## How to run this session

- Keep it playful but brief. One or two short sentences per message. A little fun is good, and a wall of text isn't.
- Ask one question at a time. Offer the default first and mark it as the default.
- If you have a tool for asking questions with options, use it (in Claude Code that's `AskUserQuestion`). Otherwise ask in plain text with a short numbered list.
- Apply each choice as soon as it's made, then tell the user what to look for on their desktop. Changes show within about 2 seconds, with no restart.
- Link the live demo for each setting so they can see it before choosing. Each one has its own section on the site, at `https://jamesbrooks.github.io/agent-critters/#<key>` (for example `https://jamesbrooks.github.io/agent-critters/#labels`). The demos are listed with each question below.
- Never run anything destructive: no `rm -rf`, no `defaults delete` of the whole domain, nothing under `sudo`, and don't touch files outside the clone, `~/Library/LaunchAgents` and the app's settings. Ask before anything that installs software or starts the app at login.
- If a command fails, stop. Show the user the error in a sentence and ask how they want to go on. Don't try workarounds on your own.
- Settings live in `net.jamesbrooks.agent-critters`. The settings reference has every key, its values and its default: read `docs/SETTINGS.md` in a clone, or `https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/docs/SETTINGS.md`. Read it if you're unsure about anything.

### How to apply a setting

Use the `agent-critters` command if it's installed:

```sh
agent-critters config <key> <value>
```

If `command -v agent-critters` finds nothing, use `defaults` instead:

```sh
defaults write net.jamesbrooks.agent-critters <key> <value>
```

Write true/false values with `-bool true` or `-bool false` when you use `defaults`. If the user picks the default, there's nothing to write. If they change their mind back to the default, reset that one key with `agent-critters config --reset <key>` or `defaults delete net.jamesbrooks.agent-critters <key>`.

## 1. Say hello

Greet the user and say in one sentence what's about to happen: you'll check a few things, install Agent Critters, then pick critters and labels together while they watch. Ask if they're ready.

## 2. Check the prerequisites

Check each one, and say what you found in a single short line.

- **macOS 14 or later.** Run `sw_vers -productVersion`. If it's older, explain that Agent Critters needs macOS 14 and stop.
- **Rex (optional).** Run `command -v rex`. Without Rex, Agent Critters still finds Claude Code and Codex sessions on its own. With it, labels get pane titles and better states, and agents like agy, Pi and OpenCode get critters too. Mention this in a sentence. Don't install Rex unless the user asks.

## Install

1. **See if it's already installed.** Run `~/.local/bin/agent-critters version`. If that works, run `~/.local/bin/agent-critters update` instead of installing, then skip to step 4.

2. **Install the latest release.** Ask before starting it at login (that's the default and what the installer does). If the current folder is a clone of this repo (it has `scripts/install.sh`), run `scripts/install.sh`. Otherwise:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash
   ```

   It needs no sudo and asks no questions. It installs to `~/Applications/AgentCritters.app`, adds a LaunchAgent so it starts at login, starts it, and puts the `agent-critters` command in `~/.local/bin`. It removes the macOS quarantine flag and says so; that's expected, because the app isn't notarized. A non-zero exit means it failed: show the user the message and stop.

   If the user would rather build from source, follow "Build from source" in `docs/DEVELOPING.md` instead. That needs Swift 6 (`swift --version`; if it's missing, ask before running `xcode-select --install`).

3. **PATH.** If the installer said `~/.local/bin` isn't on PATH, ask the user before adding the line it printed to their shell profile. Until then, use the full path `~/.local/bin/agent-critters`.

4. **Check it's running.** Run `agent-critters status`. Exit code 0 means it's running. Ask the user to look at the bottom of their main display: there should be a crab for each running agent, including one for you. If they don't see one, stop and ask.

## 3. Choose a setup

Ask these in order, one at a time. Apply each answer straight away, then point out what changed. If the user says "defaults are fine" at any point, skip to the summary.

1. **Which displays?** `main` (default), `portrait` (the first portrait display, or the main one if there isn't one), or `all`. If they pick `all` and have more than one display, also ask about `spread`: `mirror` (default, every critter on each screen) or `split` (each critter lives on one screen). Demo: `https://jamesbrooks.github.io/agent-critters/#displays`.
2. **Which critters?** `crabs` (default), `all`, a group (`sea`, `land`, `sky`, `fantasy`, `bot`, `snack`, `dog`), or a mix of groups and ids such as `crabs,frog,owl`. Demo: `https://jamesbrooks.github.io/agent-critters/#critters` shows every critter with its id, and `https://jamesbrooks.github.io/agent-critters/#critters-setting` shows the groups. Key: `critters`.
3. **Label style?** `hush` (default), `pill`, `minimal`, `bubble`, `sign`, `tag`, `attention`, `pixel` or `none`. Demo: `https://jamesbrooks.github.io/agent-critters/#labels`. Key: `labels`. Unless they picked `none`, also ask how labels should mark done, waiting and failed agents: a small glyph such as ✓ (default, `glyph`) or a coloured dot (`dot`). Key: `labelMarks`.
4. **Token counts on labels?** Yes (default) or no. This adds the agent's context size, such as `142k`, to the label's detail line. Demo: `https://jamesbrooks.github.io/agent-critters/#labelTokens`. Key: `labelTokens`.
5. **Activity line?** No (default, `off`) or yes (`rules`). It adds a few words on what each agent is doing now, like "Running swift test". Demo: `https://jamesbrooks.github.io/agent-critters/#activity`. Key: `activity`.
6. **Allow model summaries?** Only ask if they kept the activity line. No (default, `rules`) or yes (`model`, or `auto`). In one line, explain the trade-off: model summaries can read better, but they send a short excerpt (about 1 KB) of each agent's recent activity to that agent's own provider (Claude or OpenAI), while `rules` keeps everything on the Mac. If they say yes, you can mention `activityModel` (`same` by default, or `claude` or `codex`).
7. **Size?** `context` (default: grows with the agent's context, double size at 200k tokens), `random` (a fixed size per agent) or `fixed` (all the same). Demo: `https://jamesbrooks.github.io/agent-critters/#size`. Key: `size`.
8. **How big are the pixels?** `3` (default), or anything from `2` to `5`. Demo: `https://jamesbrooks.github.io/agent-critters/#scale`. Key: `scale`.
9. **Walking pace?** `1` (default), slower like `0.5`, or faster like `2` (from 0.25 to 4). Then ask whether bigger critters should walk slower (default, `sizeSpeed true`) or all at the same pace (`false`). Demos: `https://jamesbrooks.github.io/agent-critters/#speed`, `https://jamesbrooks.github.io/agent-critters/#sizeSpeed`. Keys: `speed`, `sizeSpeed`.
10. **Interactions?** All four (default: scuffle, wave, leapfrog, dance), a few of them, or `none`. Demo: `https://jamesbrooks.github.io/agent-critters/#interactions`. Key: `interactions`, as a comma list.
11. **How often?** Only ask if interactions are on. At most one every `20` seconds per display (default), or another number from 5 to 3600. Demo: `https://jamesbrooks.github.io/agent-critters/#interactionInterval`. Key: `interactionInterval`.
12. **Arrivals?** Drop in and dig out (default) or a plain fade. Demo: `https://jamesbrooks.github.io/agent-critters/#arrivals`. Key: `arrivals`.
13. **Update automatically?** No (default: a frog with a balloon appears in the corner when a new release is out, showing the command to run) or yes (the app installs new releases itself). Key: `autoUpdate`.

## 4. Wrap up

Show the settings they changed as one short list, with the command for each. Get them from `agent-critters config` if it's installed, or `defaults read net.jamesbrooks.agent-critters`. Then tell them, in a few lines:

- To change a setting later: `agent-critters config <key> <value>` (or `defaults write net.jamesbrooks.agent-critters <key> <value>`).
- To reset one: `agent-critters config --reset <key>` (or `defaults delete net.jamesbrooks.agent-critters <key>`). To reset them all: `agent-critters config --reset`.
- To get the latest version: `agent-critters update`. If the command isn't installed, run `git pull` and `scripts/build-app.sh` in the clone, then `launchctl kickstart -k gui/$(id -u)/net.jamesbrooks.agent-critters`.
- Every setting, with live demos: `https://jamesbrooks.github.io/agent-critters/`. The full reference: `docs/SETTINGS.md`.

End with a short, cheerful goodbye from you and your critter.
