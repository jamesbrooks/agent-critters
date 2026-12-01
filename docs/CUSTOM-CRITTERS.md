# Custom critters

You can add your own critters, or change the built-in ones, with critter packs. A pack is a `.json` file of critters in the same format as the app's own [`critters.json`](../Sources/AgentCritters/Resources/critters.json), so the built-in critters are good examples to copy.

## Where packs go

Put pack files in:

```
~/Library/Application Support/net.jamesbrooks.agent-critters/critters/
```

Create the folder if it isn't there. You can have as many packs as you like, up to 100 files of 1 MB each. The app reads them when it starts, so run `agent-critters restart` after adding or changing one.

To check what loaded, run:

```sh
agent-critters critters
```

It lists every critter by group, marks the ones that came from a pack, and says what each pack replaced and why any critter was skipped.

## How packs combine

- The built-in critters load first, then each pack in file name order (`2-sea.json` comes before `10-mine.json`).
- A critter with a new id joins its group. If the group is new, the pack creates it. A pack can use as many groups as it likes.
- A critter with the same id as one already loaded replaces it, wherever it came from. Ids ignore case. So to change a built-in critter, copy it into a pack and edit it. If two packs use the same id, the later file wins.
- Groups are never replaced, only added to.
- An id can't also be a group name (`sea` or `seas`), and a group can't be named after a critter id, because the `critters` setting couldn't tell them apart. The newer one is skipped.

Once a pack is loaded, its critters work in the [`critters` setting](SETTINGS.md#critters) like any other: `agent-critters config critters crabs,space`.

## The format

A pack is a list of critters:

```json
[
  {
    "id": "boxcrab",
    "name": "Box crab",
    "group": "crab",
    "eyeRow": 1,
    "rows": [
      "D........D",
      "DD.EP.PE.D",
      "DBBBBBBBBD",
      "DBHHHHHHBD",
      "DBBBBBBBBD",
      ".DDDDDDDD."
    ],
    "raised": { "0": "DD......DD" },
    "walk": [
      [".L.L..L.L."],
      ["L.L....L.L"]
    ],
    "facesWalk": false,
    "hats": true,
    "palette": { "B": "#2ECC71" }
  }
]
```

- `id`: letters, digits and hyphens. Must not be `all`.
- `group`: lowercase letters, digits and hyphens. Must not be `all`.
- `name`: optional, defaults to the id.
- `rows`: the body, top to bottom, one letter per pixel. Every row in `rows`, `raised` and `walk` must be the same width.
- `eyeRow`: the row with the eyes. Eyes (`E` and `P`) can only be in this row, and it must have at least one `E`.
- `raised`: optional rows to swap in when the critter waves, cheers or dances, keyed by row number.
- `walk`: two or more frames of legs, drawn under the body. Each frame is a list of rows, all the same height.
- `facesWalk`: optional, `true` for a critter drawn side-on, so it's flipped to face the way it walks.
- `hats`: optional, `false` to never give it a hat.
- `palette`: optional colours, as `"letter": "#RRGGBB"`.

A critter can be up to 32 pixels wide and 24 tall, counting its legs.

## Colours

Each letter is a colour, and `.` is see-through.

| Letter | Colour |
| --- | --- |
| `B` | Body: each agent gets its own random colour |
| `H` | Highlight: the body colour, lighter |
| `D` | Dark: the body colour, darker, for outlines |
| `L` | Legs: same as `D` |
| `C` | The agent's hat colour |
| `E` | Eye white |
| `P` | Pupil |
| `K` `W` | Near black, off white |
| `R` `Y` `M` `O` | Red, yellow, pink, orange |
| `G` `U` `N` `S` | Green, blue, brown, grey |

Leave `B` out of `palette` and each agent tints the critter a different colour. Set `B` (and `H`, `D` and `L` if you want) to give it fixed colours. `palette` can change any letter, so a critter can have up to 17 colours of its own.
