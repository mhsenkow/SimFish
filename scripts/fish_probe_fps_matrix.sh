#!/usr/bin/env bash
# HOLISTIC #099 / QA-036 — matched behaviour-probe runs across render caps with
# automated tolerance gating and verdict.json.
# Usage: ./scripts/fish_probe_fps_matrix.sh [scenario] [seed]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCENARIO="${1:-valli_jungle}"
SEED="${2:-4242}"
STAMP="$(date +%Y%m%d_%H%M%S)"
OUT_DIR="${FISH_PROBE_MATRIX_OUT:-${ROOT}/output/fish_probe_matrix/${STAMP}}"
mkdir -p "${OUT_DIR}"
export FISH_PROBE_SCENARIO="${SCENARIO}"
export FISH_PROBE_FIXED_SEED="${SEED}"
export FISH_PROBE_WARMUP_S="${FISH_PROBE_WARMUP_S:-12}"
export FISH_PROBE_SAMPLE_S="${FISH_PROBE_SAMPLE_S:-20}"
export FISH_PROBE_STOCK="${FISH_PROBE_STOCK:-guppy:8,glassdart:10,corydoras:4,betta:2}"

run_failures=0

run_cell() {
  local label="$1"
  local max_fps="$2"
  local time_scale="$3"
  export FISH_PROBE_MAX_FPS="${max_fps}"
  export FISH_PROBE_TIME_SCALE="${time_scale}"
  export FISH_PROBE_OUT="${OUT_DIR}/${label}.txt"
  echo "== ${label} (max_fps=${max_fps} ts=${time_scale}) =="
  if ! "${ROOT}/scripts/dev_run.sh" --headless --path "${ROOT}/shaders-godot/godot-project" \
    res://dev/fish_behaviour_probe.tscn; then
    echo "[fish_probe_fps_matrix] FAIL cell=${label}" >&2
    run_failures=$((run_failures + 1))
  fi
}

run_cell fps30 30 1
run_cell fps60 60 1
run_cell fps0  0  1
run_cell fps60_ts4 60 4

{
  echo "fish_probe_fps_matrix scenario=${SCENARIO} seed=${SEED}"
  echo "tolerated: dart% ±8pp; path_len_xz ±12%; tank_age_delta ≈ sample_sim_s"
  echo "run_failures: ${run_failures}"
  echo "artifacts: ${OUT_DIR}"
  for f in "${OUT_DIR}"/*.txt; do
    [[ -f "$f" ]] || continue
    echo "--- $(basename "$f") ---"
    grep -E '^(fish_behaviour_probe|holistic_099|frame_ms)' "$f" || true
  done
} | tee "${OUT_DIR}/SUMMARY.txt"

python3 - "${OUT_DIR}" "${run_failures}" <<'PY'
import json, re, sys
from pathlib import Path

out_dir = Path(sys.argv[1])
run_failures = int(sys.argv[2])
metrics = {}
for label in ("fps30", "fps60", "fps0", "fps60_ts4"):
    p = out_dir / f"{label}.txt"
    if not p.exists():
        continue
    txt = p.read_text(errors="replace")
    m_path = re.search(r"path_len_xz=([0-9.]+)", txt)
    m_dart = re.search(r"dart_pct=([0-9.]+)", txt)
    metrics[label] = {
        "path_len_xz": float(m_path.group(1)) if m_path else None,
        "dart_pct": float(m_dart.group(1)) if m_dart else None,
    }

tolerance_failures = []
ref = metrics.get("fps60", {})
for cmp_label in ("fps30", "fps0"):
    cur = metrics.get(cmp_label, {})
    if ref.get("dart_pct") is not None and cur.get("dart_pct") is not None:
        if abs(cur["dart_pct"] - ref["dart_pct"]) > 8.0:
            tolerance_failures.append(f"{cmp_label} dart_pct delta > 8pp ({cur['dart_pct']} vs {ref['dart_pct']})")
    if ref.get("path_len_xz") and cur.get("path_len_xz") is not None:
        rel = abs(cur["path_len_xz"] - ref["path_len_xz"]) / max(ref["path_len_xz"], 1e-6)
        if rel > 0.12:
            tolerance_failures.append(f"{cmp_label} path_len_xz delta > 12% ({cur['path_len_xz']} vs {ref['path_len_xz']})")

verdict = {
    "tool": "fish_probe_fps_matrix",
    "run_failures": run_failures,
    "tolerance_failures": tolerance_failures,
    "metrics": metrics,
    "passed": run_failures == 0 and len(tolerance_failures) == 0,
}
(out_dir / "verdict.json").write_text(json.dumps(verdict, indent=2) + "\n")
if not verdict["passed"]:
    print("FAIL:", tolerance_failures, file=sys.stderr)
    sys.exit(1)
PY
echo "Wrote ${OUT_DIR}/SUMMARY.txt and ${OUT_DIR}/verdict.json"
