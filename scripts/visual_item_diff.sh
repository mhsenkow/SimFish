#!/usr/bin/env bash
# VISUAL_TRUTH_500 #008 — Per-item visual diff ritual.
# Usage: scripts/visual_item_diff.sh <item_number> [baseline_png]
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <item_number> [baseline_png]" >&2
  exit 2
fi

ITEM_NUM="$1"
BASELINE="${2:-}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${ROOT}/output/visual_truth/${ITEM_NUM}"
mkdir -p "${OUT_DIR}"

SCENARIO="${VISUAL_CAPTURE_SCENARIO:-valli_jungle}"
LOOK="${VISUAL_CAPTURE_LOOK:-pixel}"

echo "[visual_item_diff] item=${ITEM_NUM} scenario=${SCENARIO} look=${LOOK} out=${OUT_DIR}"
VISUAL_CAPTURE_SCENARIO="${SCENARIO}" \
VISUAL_CAPTURE_LOOK="${LOOK}" \
VISUAL_CAPTURE_OUT="${OUT_DIR}" \
  "${ROOT}/scripts/dev_run.sh" --path "${ROOT}/shaders-godot/godot-project" res://dev/visual_capture.tscn

LATEST_PNG="$(ls -t "${OUT_DIR}"/*.png 2>/dev/null | head -n 1 || true)"
if [ -n "${BASELINE}" ] && [ -f "${BASELINE}" ] && [ -n "${LATEST_PNG}" ]; then
  python3 "${ROOT}/tools/look_diff.py" "${BASELINE}" "${LATEST_PNG}" "${OUT_DIR}/diff.png"
  echo "[visual_item_diff] diff written to ${OUT_DIR}/diff.png"
else
  echo "[visual_item_diff] capture saved under ${OUT_DIR} (pass a baseline PNG as arg 2 for look_diff)"
fi
