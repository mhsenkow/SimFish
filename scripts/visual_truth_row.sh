#!/usr/bin/env bash
# VISUAL_TRUTH_500 #014 — Section baseline rows.
#
# Captures the fixed shot set for one doc section into
# output/visual_truth/baseline_s<section>/ before work starts, so section diffs
# have an anchor.
#
# Usage:
#   scripts/visual_truth_row.sh <section>
#   scripts/visual_truth_row.sh 02
#
# Override defaults (optional):
#   VISUAL_TRUTH_SETTLE=360 scripts/visual_truth_row.sh 05
#   VISUAL_TRUTH_SCENARIO=reef VISUAL_TRUTH_ANGLES=hero,close scripts/visual_truth_row.sh 09
#
# Fixed shot sets (section → harness):
#   01  inspect four angles (wide/front/macro/top)
#   02  visual_capture valli_jungle — water angles (surface, photo, photo_up, hero)
#   03  visual_capture valli_jungle — fit,close at dawn/noon/dusk/night
#   04  visual_capture hex_jungle — vessel glass (fit, hero, close)
#   05  visual_capture iwagumi — substrate bed (fit, close, front)
#   06  visual_capture blackwater — hardscape (fit, close, front)
#   07  visual_capture valli_jungle — fish scale (close, hero, front)
#   08  plant_inspect + visual_capture valli_jungle (fit, close)
#   09  visual_capture reef — small life (close, hero, fit)
#   10  visual_capture valli_jungle — surface + debris (hero, close, surface)
#   11  visual_capture beginner_sandbox — room context (fit, hero)
#   12  visual_capture valli_jungle — full angle kit
#   13  ui_capture wide pass (1152×648)
#   14  visual_baseline_matrix — valli_jungle day + night (fit, close)
set -euo pipefail

if [ "$#" -lt 1 ]; then
	echo "Usage: $0 <section>" >&2
	echo "  section: 01–14 (e.g. 02)" >&2
	exit 2
fi

SECTION_RAW="$1"
SECTION_NUM="$(echo "$SECTION_RAW" | sed -E 's/^[sS]*0*//')"
if [ -z "$SECTION_NUM" ] || ! [[ "$SECTION_NUM" =~ ^[0-9]+$ ]]; then
	echo "Invalid section: $SECTION_RAW (expected 01–14)" >&2
	exit 2
fi
if (( SECTION_NUM < 1 || SECTION_NUM > 14 )); then
	echo "Section out of range: $SECTION_RAW (expected 01–14)" >&2
	exit 2
fi
SECTION="$(printf '%02d' "$SECTION_NUM")"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/shaders-godot/godot-project"
OUT_DIR="${ROOT}/output/visual_truth/baseline_s${SECTION}"
SETTLE="${VISUAL_TRUTH_SETTLE:-240}"
LOOK="${VISUAL_CAPTURE_LOOK:-pixel}"

mkdir -p "$OUT_DIR"

_run_id=0
run_dev() {
	local label="${1:-run}"
	shift || true
	_row_id=$((_row_id + 1))
	export GODOT_SCRATCH_NAME="walstad_loom_vt_row_s${SECTION}_${label}_${_row_id}_$$"
	export GODOT_DEV_OUT_ROOT="${OUT_DIR}/dev_run/${label}_${_row_id}"
	mkdir -p "$GODOT_DEV_OUT_ROOT"
	"$ROOT/scripts/dev_run.sh" --path "$PROJECT" "$@"
}

run_inspect() {
	local out_prefix="$1"
	echo "[visual_truth_row] section=s${SECTION} harness=inspect settle=${SETTLE} out=${out_prefix}"
	run_dev inspect res://dev/inspect.tscn -- "settle=${SETTLE}" "out=${out_prefix}" "look=${LOOK}"
}

run_capture() {
	local out_dir="$1"
	local scenario="$2"
	local angles="$3"
	local day_phase="${4:-0.25}"
	echo "[visual_truth_row] section=s${SECTION} harness=visual_capture scenario=${scenario} angles=${angles} settle=${SETTLE} look=${LOOK} out=${out_dir}"
	VISUAL_CAPTURE_SCENARIO="${scenario}" \
	VISUAL_CAPTURE_LOOK="${LOOK}" \
	VISUAL_CAPTURE_SETTLE="${SETTLE}" \
	VISUAL_CAPTURE_ANGLES="${angles}" \
	VISUAL_CAPTURE_DAY_PHASE="${day_phase}" \
	VISUAL_CAPTURE_OUT="${out_dir}" \
		run_dev capture res://dev/visual_capture.tscn
}

run_plant_inspect() {
	local out_prefix="$1"
	echo "[visual_truth_row] section=s${SECTION} harness=plant_inspect settle=${SETTLE} out=${out_prefix}"
	run_dev plant res://dev/plant_inspect.tscn -- "settle=${SETTLE}" "out=${out_prefix}" "look=${LOOK}"
}

run_ui_capture() {
	echo "[visual_truth_row] section=s${SECTION} harness=ui_capture settle=${SETTLE} out=${OUT_DIR}"
	UI_CAPTURE_OUT="${OUT_DIR}" \
	UI_CAPTURE_SETTLE="${SETTLE}" \
	UI_CAPTURE_PASSES="${UI_CAPTURE_PASSES:-1152x648}" \
	UI_CAPTURE_SCENARIO="${UI_CAPTURE_SCENARIO:-beginner_sandbox}" \
		run_dev ui res://dev/ui_capture.tscn
}

run_baseline_matrix() {
	echo "[visual_truth_row] section=s${SECTION} harness=visual_baseline_matrix out=${OUT_DIR}"
	VISUAL_BASELINE_OUT="${OUT_DIR}" \
	VISUAL_BASELINE_SETTLE="${SETTLE}" \
	VISUAL_BASELINE_SCENARIOS="${VISUAL_BASELINE_SCENARIOS:-valli_jungle}" \
	VISUAL_BASELINE_PHASES="${VISUAL_BASELINE_PHASES:-day:0.25,night:0.75}" \
	VISUAL_BASELINE_ANGLES="${VISUAL_BASELINE_ANGLES:-fit,close}" \
	VISUAL_BASELINE_MOTION="${VISUAL_BASELINE_MOTION:-0}" \
		"$ROOT/scripts/visual_baseline_matrix.sh"
}

SCENARIO="${VISUAL_TRUTH_SCENARIO:-}"
ANGLES="${VISUAL_TRUTH_ANGLES:-}"

echo "[visual_truth_row] section=s${SECTION} out=${OUT_DIR}"

if [ -n "${SCENARIO}" ] && [ -n "${ANGLES}" ]; then
	run_capture "${OUT_DIR}" "${SCENARIO}" "${ANGLES}"
elif [ -n "${SCENARIO}" ] || [ -n "${ANGLES}" ]; then
	echo "Set both VISUAL_TRUTH_SCENARIO and VISUAL_TRUTH_ANGLES to override the section shot set." >&2
	exit 2
else
	case "$SECTION" in
		01)
			run_inspect "${OUT_DIR}/inspect_"
			;;
		02)
			run_capture "${OUT_DIR}" valli_jungle "surface,photo,photo_up,hero"
			;;
		03)
			for spec in dawn:0 noon:0.25 dusk:0.5 night:0.75; do
				name="${spec%%:*}"
				phase="${spec##*:}"
				run_capture "${OUT_DIR}/${name}" valli_jungle "fit,close" "${phase}"
			done
			;;
		04)
			run_capture "${OUT_DIR}" hex_jungle "fit,hero,close"
			;;
		05)
			run_capture "${OUT_DIR}" iwagumi "fit,close,front"
			;;
		06)
			run_capture "${OUT_DIR}" blackwater "fit,close,front"
			;;
		07)
			run_capture "${OUT_DIR}" valli_jungle "close,hero,front"
			;;
		08)
			run_plant_inspect "${OUT_DIR}/plant_"
			run_capture "${OUT_DIR}/tank" valli_jungle "fit,close"
			;;
		09)
			run_capture "${OUT_DIR}" reef "close,hero,fit"
			;;
		10)
			run_capture "${OUT_DIR}" valli_jungle "hero,close,surface"
			;;
		11)
			run_capture "${OUT_DIR}" beginner_sandbox "fit,hero"
			;;
		12)
			run_capture "${OUT_DIR}" valli_jungle "hero,fit,front,close,surface,photo,photo_up"
			;;
		13)
			run_ui_capture
			;;
		14)
			run_baseline_matrix
			;;
		*)
			echo "Unhandled section s${SECTION}" >&2
			exit 2
			;;
	esac
fi

{
	echo "# VISUAL_TRUTH section baseline s${SECTION}"
	echo
	echo "- section: \`s${SECTION}\`"
	echo "- settle frames: \`$SETTLE\`"
	echo "- look: \`$LOOK\`"
	echo "- commit: \`$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)\`"
	echo
	echo "Diff a later capture with:"
	echo
	echo '```bash'
	echo "tools/look_diff.py ${OUT_DIR}/<baseline>.png <new>.png ${OUT_DIR}/diff.png"
	echo '```'
} >"${OUT_DIR}/SUMMARY.md"

echo "[visual_truth_row] done → ${OUT_DIR} (see SUMMARY.md)"