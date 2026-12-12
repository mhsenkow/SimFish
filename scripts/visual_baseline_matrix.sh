#!/usr/bin/env bash
# Visual baseline matrix (HOLISTIC #002).
#
# Captures beginner, Valli, blackwater, reef, and a nonrectangular tank at day
# and night through the real main.tscn path, writing comparable fit + close
# images plus meta.json (seed, tier, resolution, clock, build, settle).
#
# Improves on the one-off holistic_review_20261001 sample by:
#   - covering five scenarios × two clocks instead of a single Valli midday
#   - always recording meta.json beside metrics.txt
#   - routing through scripts/dev_run.sh so the player's tanks stay untouched
#   - grading with camera-intent profiles (HOLISTIC #003)
#
# Also renders motion-lab stills (CREATURE_MOTION_700 #105): a few species on
# the neutral motion-lab stage at fixed tail-beat phases, side | top | front,
# so a motion change shows up in the same baseline as a lighting change.
#
# Usage:
#   scripts/visual_baseline_matrix.sh
#   VISUAL_BASELINE_SETTLE=360 scripts/visual_baseline_matrix.sh
#   VISUAL_BASELINE_SCENARIOS="valli_jungle,hex_jungle" scripts/visual_baseline_matrix.sh
#   VISUAL_BASELINE_SCENARIOS=all scripts/visual_baseline_matrix.sh   # every SCENARIOS id
#   VISUAL_BASELINE_SCENARIOS=none scripts/visual_baseline_matrix.sh   # motion stills only
#   VISUAL_BASELINE_MOTION=0 ...                                         # skip motion stills
#   VISUAL_BASELINE_MOTION_SPECIES="guppy,shrimp:crab" VISUAL_BASELINE_MOTION_PHASES="0,0.5" ...
#
# Output: output/visual_baselines/<stamp>/<scenario>/<day|night>/{fit,close}.png
#         output/visual_baselines/<stamp>/motion_lab/<species>_phaseNNN.png
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEV_RUN="$ROOT/scripts/dev_run.sh"
PROJECT="$ROOT/shaders-godot/godot-project"
STAMP="${VISUAL_BASELINE_STAMP:-$(date -u +%Y%m%dT%H%M%SZ)}"
OUT_ROOT="${VISUAL_BASELINE_OUT:-$ROOT/output/visual_baselines/$STAMP}"
SETTLE="${VISUAL_BASELINE_SETTLE:-360}"
ANGLES="${VISUAL_BASELINE_ANGLES:-fit,close}"
SCENARIOS_CSV="${VISUAL_BASELINE_SCENARIOS:-beginner_sandbox,valli_jungle,blackwater,reef,hex_jungle}"
# Comma list. Unset keeps the historical layout (pixel, no look directory).
LOOKS_CSV="${VISUAL_BASELINE_LOOKS:-}"
# HOLISTIC #060 — dawn/noon/dusk/night stills (override with VISUAL_BASELINE_PHASES).
PHASES_CSV="${VISUAL_BASELINE_PHASES:-dawn:0,noon:0.25,dusk:0.5,night:0.75}"
MOTION="${VISUAL_BASELINE_MOTION:-1}"
MOTION_SPECIES="${VISUAL_BASELINE_MOTION_SPECIES:-guppy,betta,corydoras,shrimp:crab}"
MOTION_PHASES="${VISUAL_BASELINE_MOTION_PHASES:-0,0.25,0.5,0.75}"

if [[ "$SCENARIOS_CSV" == "all" ]]; then
	# Resolve every scenario_picker.gd SCENARIOS id (order preserved).
	SCENARIOS_CSV="$(
		python3 - "$PROJECT/scripts/scenario_picker.gd" <<'PY'
import re, sys
from pathlib import Path
text = Path(sys.argv[1]).read_text()
ids = re.findall(r'"id":\s*"([^"]+)"', text)
# SCENARIOS block is the only place these ids appear as "id": "..."
print(",".join(ids))
PY
	)"
	if [[ -z "$SCENARIOS_CSV" ]]; then
		echo "[visual_baseline] failed to resolve SCENARIOS=all from scenario_picker.gd" >&2
		exit 1
	fi
	echo "[visual_baseline] SCENARIOS=all → $(echo "$SCENARIOS_CSV" | tr ',' '\n' | wc -l | tr -d ' ') templates"
fi

mkdir -p "$OUT_ROOT"
SUMMARY="$OUT_ROOT/SUMMARY.md"
{
	echo "# Visual baseline matrix"
	echo
	echo "- stamp: \`$STAMP\`"
	echo "- settle frames: \`$SETTLE\`"
	echo "- angles: \`$ANGLES\`"
	echo "- commit: \`$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)\`"
	echo
	echo "| Scenario | Phase | Dir | Notes |"
	echo "|---|---|---|---|"
} >"$SUMMARY"

IFS=',' read -r -a SCENARIOS <<<"$SCENARIOS_CSV"
IFS=',' read -r -a PHASE_SPECS <<<"$PHASES_CSV"

echo "[visual_baseline] out=$OUT_ROOT scenarios=${#SCENARIOS[@]} phases=${#PHASE_SPECS[@]}"

if [[ -z "$LOOKS_CSV" ]]; then
	LOOK_IDS=("pixel")
else
	IFS=',' read -r -a LOOK_IDS <<<"$LOOKS_CSV"
fi

failed_cells=0
metric_fails=0

if [[ "$SCENARIOS_CSV" != "none" ]]; then
for look_id in "${LOOK_IDS[@]}"; do
	look_id="$(echo "$look_id" | tr -d '[:space:]')"
	[[ -z "$look_id" ]] && continue
for scenario in "${SCENARIOS[@]}"; do
	scenario="$(echo "$scenario" | tr -d '[:space:]')"
	[[ -z "$scenario" ]] && continue
	for spec in "${PHASE_SPECS[@]}"; do
		spec="$(echo "$spec" | tr -d '[:space:]')"
		name="${spec%%:*}"
		phase="${spec##*:}"
		cell="$OUT_ROOT/$scenario/$name"
		if [[ -n "$LOOKS_CSV" ]]; then
			cell="$OUT_ROOT/${look_id}/$scenario/$name"
		fi
		mkdir -p "$cell"
		echo "[visual_baseline] $scenario $name (day_phase=$phase look=${look_id:-pixel}) → $cell"
		export VISUAL_CAPTURE_OUT="$cell"
		export VISUAL_CAPTURE_SCENARIO="$scenario"
		export VISUAL_CAPTURE_DAY_PHASE="$phase"
		export VISUAL_CAPTURE_SETTLE="$SETTLE"
		export VISUAL_CAPTURE_ANGLES="$ANGLES"
		if [[ -n "$LOOKS_CSV" ]]; then
			export VISUAL_CAPTURE_LOOK="$look_id"
		fi
		export GODOT_SCRATCH_NAME="walstad_loom_baseline_${scenario}_${name}_$$"
		export GODOT_DEV_OUT_ROOT="$cell/dev_run"
		set +e
		"$DEV_RUN" --path "$PROJECT" res://dev/visual_capture.tscn
		ec=$?
		set -e
		note="ok"
		if (( ec != 0 )); then
			note="exit $ec"
			failed_cells=$((failed_cells + 1))
		elif [[ ! -f "$cell/metrics.txt" ]]; then
			note="missing metrics"
			failed_cells=$((failed_cells + 1))
		else
			fails="$(grep -c 'FAIL' "$cell/metrics.txt" || true)"
			note="$fails FAIL lines"
			metric_fails=$((metric_fails + fails))
		fi
		rel="$scenario/$name"
		if [[ -n "$LOOKS_CSV" ]]; then
			rel="$look_id/$rel"
		fi
		echo "| \`$scenario\` | \`$name\` ($phase) | \`$rel\` | $note |" >>"$SUMMARY"
	done
done
done
fi

# Motion-lab stills (#105). The lab builds no World and touches no save slot,
# but it still goes through dev_run.sh like every other capture.
if [[ "$MOTION" == "1" ]]; then
	cell="$OUT_ROOT/motion_lab"
	mkdir -p "$cell"
	echo "[visual_baseline] motion lab stills ($MOTION_SPECIES @ $MOTION_PHASES) → $cell"
	export MOTION_LAB_STILLS="$cell"
	export MOTION_LAB_STILL_SPECIES="$MOTION_SPECIES"
	export MOTION_LAB_STILL_PHASES="$MOTION_PHASES"
	export GODOT_SCRATCH_NAME="walstad_loom_baseline_motion_$$"
	export GODOT_DEV_OUT_ROOT="$cell/dev_run"
	set +e
	"$DEV_RUN" --path "$PROJECT" res://dev/motion_lab.tscn
	ec=$?
	set -e
	unset MOTION_LAB_STILLS MOTION_LAB_STILL_SPECIES MOTION_LAB_STILL_PHASES
	note="ok"
	if (( ec != 0 )); then
		note="exit $ec"
	elif [[ ! -f "$cell/stills.txt" ]]; then
		note="missing stills"
	else
		note="$(find "$cell" -maxdepth 1 -name '*_phase*.png' | wc -l | tr -d ' ') stills"
	fi
	echo "| \`motion_lab\` | \`$MOTION_PHASES\` | \`motion_lab\` | $note |" >>"$SUMMARY"
fi

{
	echo
	echo "## How to read"
	echo
	echo "Each cell has \`fit.png\`, \`close.png\`, \`metrics.txt\`, and \`meta.json\`."
	echo "Grades use camera-intent profiles from \`frame_metrics.view_profile\`:"
	echo "close views do not fail solely on the hero-view shadow floor."
	echo
	echo "\`motion_lab/<species>_phaseNNN.png\` are motion-lab stills: side | top | front"
	echo "in the creature's body frame at NNN% of a tail beat (or gait cycle), after a"
	echo "fixed 1.5 s straight cruise. Same build, same image; a diff is a motion change."
	echo
	echo "Re-run a single cell:"
	echo
	echo '```bash'
	echo "VISUAL_BASELINE_SCENARIOS=valli_jungle VISUAL_BASELINE_PHASES=day:0.25 \\"
	echo "  scripts/visual_baseline_matrix.sh"
	echo '```'
} >>"$SUMMARY"

echo "[visual_baseline] wrote $SUMMARY (failed_cells=$failed_cells metric_fails=$metric_fails)"
cat "$SUMMARY"
python3 - "$OUT_ROOT/verdict.json" "$STAMP" "$failed_cells" "$metric_fails" <<'PY'
import json, sys
from pathlib import Path
fc, mf = int(sys.argv[3]), int(sys.argv[4])
Path(sys.argv[1]).write_text(json.dumps({
    "tool": "visual_baseline_matrix",
    "stamp": sys.argv[2],
    "failed_cells": fc,
    "metric_fails": mf,
    "passed": fc == 0 and mf == 0,
}, indent=2) + "\n")
PY
if (( failed_cells > 0 )) || [[ "${VISUAL_BASELINE_STRICT:-0}" == "1" && "$metric_fails" -gt 0 ]]; then
	exit 1
fi
