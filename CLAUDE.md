# Agent Critters

## How work lands on main

No pull requests. Do each unit of work on its own branch, ideally in its own git worktree, since more than one agent may be working in this repo at once. When it's done:

1. `git fetch origin` and rebase the branch onto `origin/main` (non-interactive), resolving any conflicts.
2. Run `swift test` and `scripts/test-cli.sh`. Both must pass. If you changed the site, check it locally (`python3 -m http.server` from the repo root, then open `/docs/index.html`).
3. Fast-forward main and push: `git push origin HEAD:main`. If the push is rejected because main moved, go back to step 1.
4. Delete the branch and its worktree once they're merged.

Keep main working at every commit. CI runs the tests on every push to main.

The repo is public. Don't commit real session titles, client or project names, hostnames or personal paths, including in test fixtures; use invented examples.

## When the critters change

The README shows every critter in `docs/roster-dark.png` and `docs/roster-light.png`. When you add, remove or rename a critter in `Sources/AgentCritters/Resources/critters.json`, re-render both with `docs/render/render.sh roster-dark` and `docs/render/render.sh roster-light`. The site counts the critters itself.
