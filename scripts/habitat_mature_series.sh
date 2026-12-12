#!/usr/bin/env bash
# HOLISTIC #080 / QA-006 — five-state mature habitat capture series for one fixture.
# States: fresh | matured | biofilm | grazed_wipe | disturbed
#
# Note: visual_capture.tscn requires a real renderer (not --headless); the dummy
# renderer produces no images. Runs cleanly isolated through scripts/dev_run.sh.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAMP="$(date +%Y%m%d_%H%M%S)"
OUT="${HABITAT_SERIES_OUT:-${ROOT}/output/visual_baselines/habitat_080_${STAMP}}"
mkdir -p "${OUT}"
SCENARIO="${1:-valli_jungle}"
export VISUAL_CAPTURE_SCENARIO="${SCENARIO}"
export VISUAL_CAPTURE_ANGLES="${VISUAL_CAPTURE_ANGLES:-fit,close}"
export VISUAL_CAPTURE_DAY_PHASE="${VISUAL_CAPTURE_DAY_PHASE:-0.25}"

failures=0

capture() {
  local state="$1"
  local cfg="${2:-}"
  local settle="${3:-240}"
  export VISUAL_CAPTURE_OUT="${OUT}/${state}"
  export VISUAL_CAPTURE_SETTLE="${settle}"
  export GODOT_SCRATCH_NAME="walstad_loom_hab080_${state}_$$"
  export GODOT_DEV_OUT_ROOT="${OUT}/${state}/dev_run"
  mkdir -p "${VISUAL_CAPTURE_OUT}"
  if [[ -n "${cfg}" ]]; then
    export VISUAL_CAPTURE_CFG="${cfg}"
  else
    unset VISUAL_CAPTURE_CFG || true
  fi
  echo "== ${state} (cfg='${cfg}' settle=${settle}) =="
  if ! "${ROOT}/scripts/dev_run.sh" --path "${ROOT}/shaders-godot/godot-project" \
    res://dev/visual_capture.tscn; then
    echo "[habitat_mature_series] FAIL state=${state}" >&2
    failures=$((failures + 1))
    return
  fi
  local png_count
  png_count="$(find "${VISUAL_CAPTURE_OUT}" -maxdepth 1 -name '*.png' | wc -l | tr -d ' ')"
  if (( png_count == 0 )); then
    echo "[habitat_mature_series] FAIL state=${state}: 0 PNGs written" >&2
    failures=$((failures + 1))
  fi
}

capture fresh       "start_matured=false,cycle_start_mode=fresh"                              180
capture matured     "start_matured=true,cycle_start_mode=established"                         240
capture biofilm     "start_matured=true,cycle_start_mode=established,time_scale=16"           360
capture grazed_wipe "start_matured=true,cycle_start_mode=established,density_budget=1.4"      300
capture disturbed   "start_matured=true,cycle_start_mode=established,filter_flow_mult=1.8"    240

{
  echo "habitat_080 series scenario=${SCENARIO}"
  echo "states: fresh, matured, biofilm, grazed_wipe, disturbed"
  echo "failures: ${failures}"
  echo "out: ${OUT}"
  echo "Review: history should read through accumulated differences; oldest still leaves useful views of residents."
  ls -la "${OUT}"
} | tee "${OUT}/SUMMARY.txt"
echo "Wrote ${OUT}/SUMMARY.txt"
exit $(( failures > 0 ? 1 : 0 ))
