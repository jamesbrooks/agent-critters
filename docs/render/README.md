# Render rig

This folder draws the images in `docs/`: the README banner, the critter roster and the site's link preview. It runs the same JavaScript engine as the site in headless Chrome, with seeded randomness and a fixed time step, so the same code gives the same images every time.

## Make the images

From the repo root:

```sh
docs/render/render.sh              # every scene that has outputs
docs/render/render.sh hero og      # just these
```

A scene's `outputs` say which files it writes into `docs/`:

- `gif`: `docs/<scene>.gif`, at 1x and at most 15 fps, for browsers without AVIF.
- `avif`: `docs/<scene>.avif`, at 2x and the scene's full frame rate (30 fps for the hero).
- `png`: `docs/<scene>.png`, one frame at 2x, picked by the scene's `still` time (the last frame if it has none).

Scenes with no `outputs` are older demos of single settings. They only render when you name them, or all at once with `ALL=1`, and they go to `docs/render/out/<scene>.gif`, which git ignores.

The script prints each file's size. Set `VERBOSE=1` to also see when each interaction started, `JOBS=n` to change how many scenes render at once (default 4), and `CHROME=/path/to/chrome` if Chrome isn't in `/Applications`.

You need Google Chrome, `ffmpeg` (`brew install ffmpeg`) and, for AVIF, `avifenc` (`brew install libavif`). Each Chrome run uses its own throwaway profile in a temp folder, which is deleted afterwards.

## The village image

`docs/village.png`, in the README's village section and on the site's home page, comes from the app's own village renderer, not this rig. Remake it after changing how the village looks or how it's built:

```sh
swift build
.build/debug/AgentCritters --village sample typical /tmp/day.json 7
.build/debug/AgentCritters --village render /tmp/day.json docs/village.png --hour 18.5 --width 576 --scale 3
```

## What's here

- `engine.js` is the critter engine the site and the playground draw with: sprites, sizes, walking, drops and digs, interactions and the nine label styles. `docs/index.html`, `docs/studio.html` and `docs/editor.html` load this same file, so a change here shows up everywhere. The pixel style's font comes from `Sources/AgentCritters/Resources/PixelifySans.ttf`.
- `choreo.js` plays scripted scenes: a timeline of walks, drops, digs and interactions that loops. The README banner and the site's banner (`siteHero`) both use it, and `docs/index.html` loads it next to the engine.
- `scenes.js` describes each image: its size, length, frame rate, outputs, which critters and agents it uses, and anything scripted, like a drop-in at 0.5 seconds. Add a scene here to add an image.
- `rig.js` runs one scene: it steps the engine, draws each frame at 2x and writes the frames out as PNG data URLs.
- `render.html` loads the critters, then the scripts above.
- `render.sh` opens `render.html?scene=<name>` in headless Chrome with `--dump-dom`, decodes the frames, and writes the scene's outputs with `ffmpeg` and `avifenc`.

## Critters

`render.html`, `docs/index.html`, `docs/studio.html` and `docs/editor.html` all load `Sources/AgentCritters/Resources/critters.json` when they run (the deployed site gets a copy), so a new critter shows up on the site straight away and in the images as soon as you render them again. The roster (`roster-dark.png` and `roster-light.png`) shows every critter, so it only needs a re-render.

## Previewing a scene

Open a scene in a normal browser to watch it play:

```
docs/render/render.html?scene=hero&preview=1
```

## Opening the site and playground

`docs/index.html` is the site, `docs/studio.html` is the playground, with copyable `defaults write` lines, and `docs/editor.html` is the critter editor. Browsers don't let a `file://` page read other files, so serve the repo folder and open them over HTTP:

```sh
python3 -m http.server 8000      # from the repo root
open http://localhost:8000/docs/index.html
```

The same goes for previewing a scene: use `http://localhost:8000/docs/render/render.html?scene=hero&preview=1`. `render.sh` doesn't need a server, because it starts Chrome with `--allow-file-access-from-files`.

## Keeping it in step with the app

The engine copies the app's rules by hand, so change it when the app changes. The parts that matter most:

- `pixelSize` and `pace` match `Sizing.swift` and `Pace.swift`.
- Labels follow drops and digs but not hops, as in `PondView.swift`.
- Label styles, the badge, token counts and the activity line match `Labels.swift`. `labelFocus` isn't in the engine yet.
- How each state moves (including the error shake) matches `PondView.swift`.
- Interaction timings match `Interactions.swift`.
