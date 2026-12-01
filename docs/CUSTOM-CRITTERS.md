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

A critter can be up to 64 pixels wide and 48 tall, counting its legs.

Up to 32 wide and 24 tall, each pixel is drawn at the normal size, like the built-in critters. A bigger critter gets smaller pixels so it shows at about the same size as the rest, which lets you draw in more detail. Its hats are scaled up to match. Its pixels are always whole screen pixels, so it stays sharp, but on a non-Retina display at the smallest scale it can come out a bit smaller than the others.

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

## Drawing critters in the editor

You don't have to write the JSON by hand. The critter editor lets you paint a critter, watch it walk, and download a pack file. Open it at https://jamesbrooks.github.io/agent-critters/editor.html, or run it from a clone of the repo:

```sh
git clone https://github.com/jamesbrooks/agent-critters.git
cd agent-critters
python3 -m http.server 8000
open http://localhost:8000/docs/editor.html
```

To make a critter:

1. Click **New critter** to start from a simple blob, or pick one under **Start from a built-in** to copy it. A copy keeps the built-in's id, so it replaces that critter. Give it a new id to add it alongside instead.
2. Set its id, name and group on the right. Use an existing group like `sea` to join it, or any new name to start your own.
3. Paint on the **Body** tab. Pick a letter under **Paint**, then click or drag. Right-click, or hold ⌥, to erase. Put both eyes (`E` with a `P` beside it) on one row.
4. Change the size with **Width**, **Body rows** and **Leg rows**, and use the arrows to move the whole drawing.
5. Draw the legs on the **Legs** tabs. Each tab is one step of the walk, and **+ Legs** adds another.
6. Optionally, paint the **Raised** tab: the pose it uses to wave, cheer and dance, such as claws up.
7. To fix a colour, pick its letter and click **Fix a colour** or **Change it**. Leave `B` unfixed and each agent tints the critter its own colour.
8. Watch the preview strip. **New colours** shows other agent colours, and **Interact** sets off a scuffle, wave or leapfrog.

Under **Check**, the editor warns about anything the app would skip, and **Download pack** stays off until every critter in the pack is fine. You can keep several critters in one pack, and **Open a pack…** loads a pack file to keep working on it. Your work is saved in the browser as you go.

**Download pack** saves a `.json` file named after **File name**. Move it into the packs folder, then restart the app:

```sh
dir=~/Library/"Application Support"/net.jamesbrooks.agent-critters/critters
mkdir -p "$dir"
mv ~/Downloads/my-critters.json "$dir"
agent-critters restart
agent-critters critters
```
