#!/bin/bash
# Fetches the agent-critters command and runs `agent-critters install`. Arguments pass through, e.g. build-12.
set -euo pipefail

main() {
  local repo=${AGENT_CRITTERS_REPO:-jamesbrooks/agent-critters}
  local ref=${AGENT_CRITTERS_REF:-main}
  local source=${BASH_SOURCE[0]:-} cli
  if [ -f "$source" ] && [ -f "$(dirname "$source")/agent-critters" ]; then
    exec bash "$(dirname "$source")/agent-critters" install "$@"
  fi

  cli=$(mktemp)
  trap 'rm -f "$cli"' EXIT
  if command -v gh >/dev/null && gh auth status --hostname github.com >/dev/null 2>&1 &&
    gh api "repos/$repo/contents/scripts/agent-critters?ref=$ref" -H "Accept: application/vnd.github.raw" >"$cli" 2>/dev/null; then
    :
  elif curl -fsSL ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} -o "$cli" "https://raw.githubusercontent.com/$repo/$ref/scripts/agent-critters"; then
    :
  else
    echo "install.sh: couldn't download agent-critters from $repo. The repo is private, so log in to the GitHub CLI (brew install gh && gh auth login) or set GITHUB_TOKEN, then try again." >&2
    exit 1
  fi
  bash "$cli" install "$@"
}

main "$@"
