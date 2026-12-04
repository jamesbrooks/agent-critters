# Developing

## Build from source

Needs Xcode or the Command Line Tools (Swift 6).

```sh
git clone git@github.com:jamesbrooks/agent-critters.git
cd agent-critters
scripts/build-app.sh          # builds build/AgentCritters.app
scripts/install-login.sh      # starts that build now and at every login, and installs agent-critters
```

To try it without starting at login, run `open build/AgentCritters.app` instead, and quit it with `pkill AgentCritters`. After a rebuild, `agent-critters restart` picks it up. If Rex is installed somewhere unusual, set `REX_BIN` to the path of its `rex` binary (`CLAUDE_BIN` and `CODEX_BIN` work the same way).

## Install a particular build

Add `-s -- build-12` after `bash` in the install one-liner to install that build instead of the latest:

```sh
curl -fsSL https://raw.githubusercontent.com/jamesbrooks/agent-critters/main/scripts/install.sh | bash -s -- build-12
```

## Uninstall a source build

`agent-critters uninstall` removes the app and the login item, and `--purge` deletes your settings, cache and village files too. If you built from source and never installed the command: `launchctl bootout gui/$(id -u)/net.jamesbrooks.agent-critters`, delete `~/Library/LaunchAgents/net.jamesbrooks.agent-critters.plist`, then the folder.

## Tests

```sh
swift test
```

## Releasing

Releases are cut from `main` by pushing a tag named `build-N`, where N is the next whole number after the latest `build-*` tag (build-1, build-2, and so on). GitHub Actions runs the tests, builds a universal app with `CFBundleVersion` N, and publishes a GitHub Release with `AgentCritters.zip` and its SHA-256. Users get it with `agent-critters update`, or automatically with `autoUpdate` on. Running apps notice the new release within about half an hour and show the update frog.

To tag the tip of `main` with the next number and push it:

```sh
git fetch origin main --tags && n=$(( $(git tag -l 'build-*' | sed 's/^build-//' | sort -n | tail -n 1) + 1 )) && git tag "build-$n" origin/main && git push origin "build-$n"
```

The release workflow refuses tags that aren't `build-<integer>` or that aren't on `main`. Watch it with `gh run watch`. To redo a failed release, delete it with `gh release delete build-N --cleanup-tag` and push the tag again.

## The site

The site at https://jamesbrooks.github.io/agent-critters/ is `docs/index.html`, with the playground in `docs/studio.html` and the critter editor in `docs/editor.html`. They all draw the critters live with `docs/render/engine.js` and the app's own `critters.json`, so a new critter shows up on the site with no extra work. The engine copies the app's rules by hand, so change it when the app's movement or labels change (see `docs/render/README.md`). The editor's checks copy the rules in `Critter.swift` the same way.

To preview it, serve the repo folder and open the page:

```sh
python3 -m http.server 8000
open http://localhost:8000/docs/index.html
```

`docs/village.html` shows village mode: a live invented day, a local replay of your own day files and a postcard wall. Its sim in `docs/village/sim.js` is a by-hand port of `Sources/AgentCritters/Village`, so change both together. `node docs/village/parity.mjs` folds the sample days in JS and compares them with `docs/village/parity.txt`, which `VillageParityTests` checks against the Swift fold. After a deliberate change to the sim, update the JS, run `node docs/village/parity.mjs --write` and make sure `swift test` still passes.

`.github/workflows/pages.yml` deploys it when any of those files change on `main`, or when you run the workflow by hand. Pages has to be set to deploy from GitHub Actions in the repo's settings.

## Updating the docs images

The README's banner (`docs/hero.avif`, `docs/hero.gif` and `docs/hero.png`), the critter roster (`docs/roster-dark.png` and `docs/roster-light.png`) and the site's link preview (`docs/og.png`) are drawn by a small render rig that uses the app's own `critters.json`. Run `docs/render/render.sh` from the repo to make them again. See `docs/render/README.md`.
