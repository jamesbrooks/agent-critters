<a href="https://jamesbrooks.github.io/agent-critters/">
<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/hero.png">
  <source srcset="docs/hero.avif" type="image/avif">
  <img alt="Agent Critters, in big pixel letters. Underneath, a crab rewriting auth.ts is joined by a second crab that drops in to rewrite the same file. They scuffle in a cartoon dust cloud, the loser burrows away and the winner dances, while one waiting on you hops about and a dozing one wakes up to watch" src="docs/hero.gif" width="880">
</picture>
</a>

**A tiny pixel critter on your Mac's desktop for every coding agent you're running.**

Each Claude Code or Codex session gets its own critter, living along the bottom of your screen behind your windows. It marches while its agent works, hops on the spot when it needs you, and nods off when it's been left alone. Glance down and you'll know who's busy and who's waiting on you.

<h3 align="center"><a href="https://jamesbrooks.github.io/agent-critters/">Meet the critters and try every setting live on the site</a></h3>

## Install

Needs macOS 14 or later.

The easy way is to paste this into Claude Code or Codex. Your agent installs the app with the default settings and shows you what you can change:

```text
Set up Agent Critters for me by following https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/SETUP.md
```

Or run the installer yourself:

```sh
curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash
```

## Meet the critters

<a href="https://jamesbrooks.github.io/agent-critters/#critters">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/roster-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/roster-light.png">
  <img src="docs/roster-dark.png" width="880" alt="Every critter with its name underneath: crabs, sea creatures, land animals, sky critters, fantasy creatures, bots, snacks and twelve dog breeds">
</picture>
</a>

You can also make your own critters, or restyle these, with [critter packs](docs/CUSTOM-CRITTERS.md).

## Village mode

<img src="docs/village.png" width="880" alt="A small pixel village at night: a windmill, a well, a bell tower, a workshop, thatched huts and a brick bakery along a road of lamp posts, with farm plots, trees on the left and the sea on the right">

Turn on village mode and a small pixel village grows behind your critters from the day's work. Each repo your agents work in gets a home, commits light lamps and open new buildings, and the village starts over each morning while a few landmarks stay for good. It's off by default and stays on your Mac. It's new, so how fast it grows may change in later releases.

```sh
agent-critters config mode village
```

[Critter Village](docs/VILLAGE.md) explains what builds what, and [the village page](https://jamesbrooks.github.io/agent-critters/village.html) plays out an invented day.
