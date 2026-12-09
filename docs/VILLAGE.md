# Critter Village

Village mode adds a small pixel village behind your critters. It grows from the day's work, starts again each morning, and keeps a few big landmarks for good. It's off unless you turn it on, and it stays on your Mac.

```sh
agent-critters config mode village    # turn it on
agent-critters config mode simple     # back to plain critters
```

## What you'll see

- **A village behind the critters.** Each repo your agents work in gets a district with a made-up hamlet name, a tent, and later a hut, cottage or house. A repo moves in once it has 15 minutes of agent work or a commit that day, so sessions left open with nothing happening don't take a spot, and up to four repos get a home each day. Shared buildings go up in the middle: a well, windmill, workshop, bell tower and bakery.
- **What builds it.** Agents that are working, finished or dozing give labour. Time spent working brings timber, stone and grain, however your agents work: two thirds is split evenly and a third follows the kind of work (edits bring timber, commands and tests stone, reads grain). Every 90 minutes of agent work digs a farm plot, up to four, and plots ripen into more grain. Finished work unlocks things, counting today's work only, so each day earns its own village: commits open the windmill and a repo's hut (2 commits that day), cottage (4) and house (15), test runs open the workshop, answered questions open the bell tower, and two farm plots open the bakery. A busy repo can build its cottage before a quiet one gets its hut.
- **Lamps.** A hamlet's first commit of the day lights a lamp post, then one more for every two commits after that, up to 8 in the village, so they keep coming through the afternoon.
- **What goes up first.** The well always comes first. After that the shared buildings go up in their usual order (windmill, workshop, bell tower, bakery), unless the day's work clearly leans another way: a test-heavy day gets the workshop first, a day of answering questions the bell tower, a day of commits the windmill, and a long day whose farm plots are all dug the bakery.
- **A little different each day.** Each morning the village is laid out a bit differently: hamlets take the four home spots in a new order, and the windmill, workshop, bell tower and bakery each pick one of two spots. The landmarks always stand in the same place, since they stay for good.
- **Signals.** The windmill turns while any agent works, the workshop chimney smokes while a command runs, and the bell swings while an agent is waiting on you. At night only the windows of repos with a working agent stay lit, and a hamlet's lamps only glow while its repo has an agent working (road lamps while any agent works).
- **Day and night.** Dusk falls at your real sunset and night an hour and a half later, worked out from your Mac's time zone (its main city in the system's time zone list), so winter evenings get dark early. Nothing asks for your location and nothing is sent. Time zones with no city, like UTC, keep fixed hours (dusk at 6:30 pm). `village sun` shows today's times.
- **On the critters.** A rain cloud follows an agent whose tests are failing, with a rainbow when they pass again. Two critters only scuffle when they've been editing the same file. When two or more of a repo's critters are resting on a display that shows the village, they sit by its campfire, toasting a marshmallow that browns the longer they wait.
- **Catching up.** The strip sits behind your windows, so when you come back to it after five minutes or more, it replays what was built meanwhile in a few seconds.
- **Each morning** yesterday's village is saved as a postcard PNG.
- **Extras.** The village is subtle by default; `villageExtras on` adds ducklings, flying stones and the morning postcard. Ducklings trail an agent for each subagent it has running, stones fly to the store when tests pass, and each morning yesterday's village folds into its postcard and slides away.
- **Critter size.** In village mode critters are drawn a little smaller than usual, and grow at most half again with context instead of doubling, so they don't hide the buildings.
- **Landmarks** (a library, harbour, lighthouse and bridge) open on your work over all days, take a sixth of the materials you earn while one is going up, and stand for good once finished. The library takes about three weeks of ordinary working days, less if your days are busy.
- **The shore and the frontier.** The village always sits against the sea on the right edge of its display. A narrow strip of water is there from the first day, and it grows into a harbour once the dock or lighthouse goes up. On a wider display, the extra ground to the left is frontier running inland to a line of trees, with a few wild trees and bushes scattered over it.
- **Narrow displays.** The village needs about 1,512 points at the default scale. On a narrower display, such as a 13-inch MacBook Air, it's drawn a screen pixel smaller (2.5 points, the critters' own size in village mode) so the whole village fits, sea included.
- **Other displays.** With critters on several displays, the village follows `spread`. With `mirror`, the default, every display shows the whole village, laid out to its own width. With `split`, one display holds the village (`villageDisplay` picks which) and the rest show its outskirts: a display to its right carries the sea on for a little, then a beach, then the road and fields, and a display to its left shows the road and fields only.

## The peek

Press ctrl+opt+v (or run `agent-critters village peek`) to open a bigger view of the village above the Dock, with its stock, what it will build next and what happened last. It closes on Esc, a click elsewhere, or after a little while. Change the shortcut with `villageKey`, or set it to `none`.

## Commands

```sh
agent-critters village ledger                 # today's counts per hamlet
agent-critters village postcard [YYYY-MM-DD]  # save a day's postcard
agent-critters village gif week.gif           # the last 7 days as a GIF
agent-critters village forget                 # delete everything the village has saved
```

## Settings

`mode`, `villageDayEnd` (the hour the village's day ends, 4 am by default, so late nights count to the day before), `villageKey`, `villageDisplay` (which display holds the village when critters are split across several) and `villageExtras` (ducklings, flying stones and the morning slide, off by default). See [SETTINGS.md](SETTINGS.md).

## What it keeps, and where

Everything is in `~/Library/Application Support/AgentCritters/village/`, readable only by you:

- `days/YYYY-MM-DD.json`: counts per repo per 15 minutes (edits, commands, tests, commits and so on, and how long agents spent working, waiting or dozing). Repos are known only by a salted hash and their hamlet name.
- `postcards/YYYY-MM-DD.png`: one postcard a day.
- `lifetime.json`: running totals and landmarks from days more than 400 days old. Day files and postcards older than that are deleted at the start of each day, after their totals are added here, so landmarks stay.

`agent-critters uninstall --purge` deletes the folder along with your settings.

It never saves file paths, file names, session titles, prompts or repo names, and it sends nothing anywhere. Real folder names only show in the peek, on your own screen, for repos the app has seen an agent in since it started. Postcards and GIFs carry hamlet names only.

You can replay your own day files in the browser on the site's village page (`docs/village.html`). It reads them locally and uploads nothing.

## Cost

In simple mode nothing here runs. In village mode the village is redrawn only when something it shows changes, and its few animations only move while their signal is on. On a MacBook with about eight agents it measured around 0.1 to 0.3 percentage points of one core on top of simple mode.
