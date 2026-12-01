#!/bin/bash
# Starts your own build (build/AgentCritters.app) now and at every login.
set -euo pipefail
cd "$(dirname "$0")/.."

[ -x build/AgentCritters.app/Contents/MacOS/AgentCritters ] || scripts/build-app.sh
scripts/agent-critters install --app build/AgentCritters.app "$@"
