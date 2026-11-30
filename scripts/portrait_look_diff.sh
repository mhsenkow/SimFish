#!/bin/zsh
# Compare two portrait frames with the shared look diff (BEAUTY_2000 #1096).
# usage: scripts/portrait_look_diff.sh a.png b.png
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ $# -ne 2 ]]; then
  echo "usage: scripts/portrait_look_diff.sh a.png b.png" >&2
  exit 1
fi
python3 "$ROOT/tools/look_diff.py" "$1" "$2"
