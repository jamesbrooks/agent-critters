# How it works

Every `pollInterval` seconds the app looks for agents and merges them into one list:

- Claude Code sessions from `~/.claude/sessions/<pid>.json` (and `$CLAUDE_CONFIG_DIR/sessions`), kept only while that process is running. Titles and context sizes come from the session's transcript.
- Codex sessions from running `codex` processes and its state database (`~/.codex/state_<n>.sqlite`, or under `$CODEX_HOME`), with context sizes from their rollouts.
- Rex, if it's running. One `rex do` script lists each pane's program and process ID, title and status. A pane whose process ID matches a session found above adds its title, state and Rex session to that agent, so each agent shows once and keeps the same critter whether Rex is running or not. Panes running agy, Pi, OpenCode or another known agent CLI get their own critters.

Installed releases also ask GitHub's API for the latest release when they start and about every 30 minutes after that, to show the update frog. That request sends nothing about you or your agents. Apart from that check, nothing leaves your Mac unless you set `activity` to `model` or `auto`.

In `village` mode the app also counts work per repo from the same transcripts and rollouts it already reads (edits, reads, commands, test results, commits, compactions and subagents) plus how long each agent spends in each state, and writes counts per 15 minutes to `~/Library/Application Support/AgentCritters/village/days/`. The village on the strip is worked out from those counts every poll. See [VILLAGE.md](VILLAGE.md).

The `pixel` label style uses [Pixelify Sans](https://github.com/eifetx/Pixelify-Sans) by The Pixelify Sans Project Authors, under the SIL Open Font License. The licence ships with the app, in `Sources/AgentCritters/Resources/PixelifySans-OFL.txt`.
