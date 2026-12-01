# Agent Critters

<a href="https://jamesbrooks.github.io/agent-critters/">
<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/hero.png">
  <source srcset="docs/hero.avif" type="image/avif">
  <img alt="Pixel crabs with labels walking along a desktop: one drops in from above, two scuffle, and one digs itself into the ground" src="docs/hero.gif" width="880">
</picture>
</a>

**A tiny pixel critter on your Mac's desktop for every coding agent you're running.**

Each Claude Code or Codex session gets its own critter, living along the bottom of your screen behind your windows. It marches while its agent works, hops on the spot when it needs you, and nods off when it's been left alone. Glance down and you'll know who's busy and who's waiting on you.

## Install

Needs macOS 14 or later.

The easy way is to paste this into Claude Code or Codex. Your agent installs the app, then helps you pick critters and labels one question at a time while you watch them change on your desktop:

```text
Set up Agent Critters for me by following https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/SETUP.md
```

Or run the installer yourself:

```sh
curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash
```

Either way, it installs to `~/Applications/AgentCritters.app`, starts it now and at every login, and adds the `agent-critters` command to `~/.local/bin`. The app isn't notarized yet, so the installer clears macOS's quarantine flag on it and tells you so.

## Meet the critters

<a href="https://jamesbrooks.github.io/agent-critters/#critters"><img src="docs/lineup.png" width="880" alt="Seven critters standing in a row: classic crab, octopus, frog, owl, ghost, robot and toast"></a>

There are 25 to pick from, crabs and frogs and bats through to a dragon and a slice of toast. **[Watch them all walk, and try every setting live, on the Agent Critters site.](https://jamesbrooks.github.io/agent-critters/)**

## Make them yours

Every setting is one command, and your desktop picks it up within a couple of seconds:

```sh
agent-critters config                  # every setting and its value
agent-critters config critters all     # bring the whole zoo
agent-critters config labels bubble    # speech bubbles instead of pills
agent-critters config --reset          # back to the defaults
```

See them all in action on [the site](https://jamesbrooks.github.io/agent-critters/#settings), or read the plain-text [settings reference](docs/SETTINGS.md).

## Handy commands

```sh
agent-critters update      # get the latest release
agent-critters version     # installed build and latest release
agent-critters status      # is it running?
agent-critters restart | stop | start
agent-critters uninstall   # add --purge to delete your settings too
```

When a new release is out, a frog floating under a balloon drifts into the bottom-right corner of your screen to tell you. Run `agent-critters update`, or let the app update itself with `agent-critters config autoUpdate true`.

## Good to know

- Critters find Claude Code and Codex sessions on their own. With Rex, labels get pane titles and better states, and agents only Rex can see (agy, Pi, OpenCode and others) get critters too.
- Apart from a quick check with GitHub for new releases, nothing leaves your Mac unless you turn on model summaries for the activity line. More in [how it works](docs/HOW-IT-WORKS.md).
- Building from source, tests and releases live in [docs/DEVELOPING.md](docs/DEVELOPING.md).
