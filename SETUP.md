# Set up Agent Critters with the user

You're an AI coding agent (Claude Code, Codex or similar). Your job is to get Agent Critters running on this Mac with its default settings as quickly as possible, then briefly let the user know what they can change.

Agent Critters is a macOS app that puts a pixel critter on the bottom of the desktop for each coding agent that's running. You're a coding agent, so you'll get a critter of your own once it's running. That's the quickest way to show the user it works.

## How to run this session

- Keep it playful but brief. One or two short sentences per message.
- Don't ask questions you don't need to. The defaults are good, so install with them and let the user change things afterwards if they want.
- Never run anything destructive: no `rm -rf`, no `defaults delete` of the whole domain, nothing under `sudo`, and don't touch files outside the clone, `~/Library/LaunchAgents` and the app's settings. Don't edit the user's shell profile without asking.
- If a command fails, stop. Show the user the error in a sentence and ask how they want to go on. Don't try workarounds on your own.

## 1. Check and install

Tell the user in one sentence that you're installing Agent Critters with the default settings. Then go straight on.

1. **macOS 14 or later.** Run `sw_vers -productVersion`. If it's older, explain that Agent Critters needs macOS 14 and stop.

2. **Already installed?** Run `~/.local/bin/agent-critters version`. If that works, run `~/.local/bin/agent-critters update` and skip to step 4.

3. **Install the latest release.** If the current folder is a clone of this repo (it has `scripts/install.sh`), run `scripts/install.sh`. Otherwise:

   ```sh
   curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash
   ```

   It needs no sudo and asks no questions. It installs to `~/Applications/AgentCritters.app`, adds a LaunchAgent so it starts at login, starts it, and puts the `agent-critters` command in `~/.local/bin`. It removes the macOS quarantine flag, which is expected because the app isn't notarized. A non-zero exit means it failed: show the user the message and stop.

   If the user asked to build from source, follow "Build from source" in `docs/DEVELOPING.md` instead.

4. **Check it's running.** Run `agent-critters status` (or `~/.local/bin/agent-critters status` if it isn't on PATH yet). Exit code 0 means it's running.

## 2. Show it off

In a few short lines, tell the user:

- To look at the bottom of their main display: there's a crab for each running agent, and one of them is you. If they say they can't see one, stop and help.
- It starts at login. If the installer said `~/.local/bin` isn't on PATH, give them the line it printed to add to their shell profile, and offer to add it for them.
- **Want something other than crabs?** There are dozens of critters (frogs, owls, dragons, dogs, snacks and more), plus label styles, sizes and interactions. They can see them all moving on the site: `https://jamesbrooks.github.io/agent-critters/`. The critter gallery is at `https://jamesbrooks.github.io/agent-critters/#critters`, where they can mix whole groups with single critters and copy the command, and the playground at `https://jamesbrooks.github.io/agent-critters/studio.html` lets them try a setup and copy its settings.
- **Village mode** grows a little pixel village behind the critters from the day's work. It's off by default. Mention it in one line, link `https://jamesbrooks.github.io/agent-critters/village.html`, and only turn it on (`agent-critters config mode village`) if they ask.
- They can just tell you what they'd like, such as "all the critters", "only dogs", "pill labels" or "show it on every display", and you'll set it. Changes show up within about 2 seconds.

Then stop and let them reply. Don't walk them through the settings one by one. If they're happy as it is, say a short cheerful goodbye from you and your critter.

## If they want to change something

Settings live in `net.jamesbrooks.agent-critters`. Read the settings reference before changing anything: `docs/SETTINGS.md` in a clone, or `https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/docs/SETTINGS.md`. It has every key, its values and its default. Each setting has a live demo at `https://jamesbrooks.github.io/agent-critters/#<key>`, such as `#labels`, which is worth linking when you change it.

Apply a setting with:

```sh
agent-critters config <key> <value>
```

If `command -v agent-critters` finds nothing, use `~/.local/bin/agent-critters`, or `defaults write net.jamesbrooks.agent-critters <key> <value>` (with `-bool true` or `-bool false` for true/false values).

Reset one with `agent-critters config --reset <key>`, or all of them with `agent-critters config --reset`.

Two settings send data off the Mac or change how the app updates, so only turn them on when the user asks for them: `activity model` or `activity auto` (sends a short excerpt of each agent's recent activity to that agent's own provider) and `autoUpdate`. Explain the trade-off in a sentence before you set either one.

After each change, tell the user what to look for on their desktop. When they're done, remind them they can run `agent-critters config` to see their settings and `agent-critters update` to get new releases, then say goodbye.
