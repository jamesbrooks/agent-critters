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
  if ! curl -fsSL -o "$cli" "https://raw.githubusercontent.com/$repo/$ref/scripts/agent-critters"; then
    echo "install.sh: couldn't download agent-critters from $repo. Check your internet connection and try again." >&2
    exit 1
  fi
  bash "$cli" install "$@"
}

main "$@"
