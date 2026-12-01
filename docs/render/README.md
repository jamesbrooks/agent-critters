# Render rig

This folder draws the GIFs in `docs/`. It runs the same JavaScript engine as the studio page in headless Chrome, with seeded randomness and a fixed time step, so the same code gives the same GIFs every time.

## Make the GIFs

From the repo root:

```sh
docs/render/render.sh                 # every scene
docs/render/render.sh hero labels-pill  # just these
```

Each scene becomes `docs/<scene>.gif`. The script prints each file's size. Set `VERBOSE=1` to also see when each interaction started, `JOBS=n` to change how many scenes render at once (default 4), and `CHROME=/path/to/chrome` if Chrome isn't in `/Applications`.

You need Google Chrome and `ffmpeg` (`brew install ffmpeg`). Nothing else is installed. Each Chrome run uses its own throwaway profile in a temp folder, which is deleted afterwards.

## What's here

- `engine.js` is the critter engine from the studio page: sprites, sizes, walking, drops and digs, interactions and the six label styles. The studio page (`docs/studio.html`) loads this same file, so a change here shows up in both.
- `scenes.js` describes each GIF: its size, length, frame rate, which critters and agents it uses, and anything scripted, like a drop-in at 0.5 seconds. Add a scene here to add a GIF.
- `rig.js` runs one scene: it steps the engine, draws each frame at 2x and writes the frames out as PNG data URLs.
- `render.html` loads the critters, then the three scripts above.
- `render.sh` opens `render.html?scene=<name>` in headless Chrome with `--dump-dom`, decodes the frames, and turns them into a looping GIF with `ffmpeg`. Frames are scaled down to 1x with area averaging, and `palettegen` and `paletteuse` keep the file small.

## Critters

`render.html` and `docs/studio.html` both load `Sources/AgentCritters/Resources/critters.json` when they run, so a new critter shows up in the docs as soon as you render them again. The critter grid (`critters.gif`) lays out every critter in the file, five to a row. If the count changes, check its height in `scenes.js`.

## Previewing a scene

Open a scene in a normal browser to watch it play:

```
docs/render/render.html?scene=hero&preview=1
```

## Opening the studio

`docs/studio.html` is a playground for trying settings, with copyable `defaults write` lines. Browsers don't let a `file://` page read other files, so serve the repo folder and open it over HTTP:

```sh
python3 -m http.server 8000      # from the repo root
open http://localhost:8000/docs/studio.html
```

The same goes for previewing a scene: use `http://localhost:8000/docs/render/render.html?scene=hero&preview=1`. `render.sh` doesn't need a server, because it starts Chrome with `--allow-file-access-from-files`.

## Keeping it in step with the app

The engine copies the app's rules by hand, so change it when the app changes. The parts that matter most:

- `pixelSize` and `pace` match `Sizing.swift` and `Pace.swift`.
- Labels follow drops and digs but not hops, as in `PondView.swift`.
- Label styles, the badge, token counts and the activity line match `Labels.swift`.
- Interaction timings match `Interactions.swift`.
