#!/usr/bin/env bash
# Launch walstad loom into the cinematic template showreel for Steam / Mac
# store screen recording. HUD stays hidden; Esc exits back to the shelf.
#
#   ./scripts/showreel_store.sh
#   GODOT_ISOLATE=1 ./scripts/showreel_store.sh   # optional scratch user data
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export WALSTAD_SHOWREEL=1
cd "$ROOT"
if [[ "${GODOT_ISOLATE:-}" == "1" ]]; then
  exec ./scripts/dev_run.sh --path shaders-godot/godot-project
fi
exec ./scripts/godot.sh --path shaders-godot/godot-project
