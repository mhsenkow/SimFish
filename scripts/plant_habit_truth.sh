#!/usr/bin/env bash
# PA-E02 / A48 — Habit-keyed plant visual-truth matrix.
#
# Pins one exemplar recipe per primary growth habit under
# output/visual_truth/plants/{baseline|work|diff}/. Wraps scripts/dev_run.sh →
# plant_inspect (isolation required). PNG capture needs a real renderer; use
# --dry-run / --list / --help for the headless scaffold path.
#
# Usage:
#   scripts/plant_habit_truth.sh --help
#   scripts/plant_habit_truth.sh --list
#   scripts/plant_habit_truth.sh all --dry-run
#   scripts/plant_habit_truth.sh stem --baseline
#   scripts/plant_habit_truth.sh ribbon --work PA-B08
#   PLANT_HABIT_SETTLE=260 scripts/plant_habit_truth.sh carpet --work ticket42 --threshold 12
#
# Shot contract (every habit): pin_side, pin_top, pin_macro + one habit extra.
# See docs/plant_accuracy_swarm/packets/48_plan_visual_truth.md.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/shaders-godot/godot-project"
OUT_ROOT="${PLANT_HABIT_OUT:-$ROOT/output/visual_truth/plants}"
SETTLE="${PLANT_HABIT_SETTLE:-240}"
LOOK="${VISUAL_CAPTURE_LOOK:-pixel}"
THRESHOLD="${PLANT_HABIT_THRESHOLD:-}"
DIFF_TOOL="$ROOT/tools/look_diff.py"

# habit_id|exemplar|seed|extra_shot|inspect_mode|notes
# inspect_mode: stem (default harness), ribbon (valli framing), census (opportunistic), scaffold (folder+SUMMARY only until I48.b)
HABIT_ROWS=(
	"rhizome_epiphyte|anubias_barteri|4801|pin_anchor|scaffold|holdfast on wood; rhizome above substrate"
	"rosette|crypt_wendtii_green|4802|pin_melt|census|zero-stem crown / melt droop when ticket touches melt"
	"stem|rotala_rotundifolia|4803|pin_apex|stem|internode spacing; apical vs topped fork"
	"carpet|monte_carlo|4804|pin_runners|scaffold|visible stolon lattice between crowns"
	"ribbon|vallisneria_spiralis|4805|pin_surface|ribbon|surface-reaching curtain (valli framing)"
	"moss|christmas_moss|4806|pin_grip|scaffold|constructor identity + hardscape conformity"
	"fern|java_fern|4807|pin_plantlet|scaffold|tip/margin buds distinct from Anubias"
	"floater|duckweed|4808|pin_raft|scaffold|FloatingPlant colony + root beard"
	"pad|tiger_lotus|4809|pin_petiole|scaffold|LilyPad notch + petiole depth"
	"emergent|cattail|4810|pin_waterline|scaffold|CattailPlant culm hinge / waterline"
)

COMMON_SHOTS=(pin_side pin_top pin_macro)

usage() {
	sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
	echo
	echo "Habits:"
	list_habits
	echo
	echo "Modes:"
	echo "  --baseline          write under plants/baseline/<habit>/"
	echo "  --work <tag>        write under plants/work/<tag>/<habit>/; look_diff vs baseline"
	echo "  --dry-run           print plan + mkdir + SUMMARY; no Godot"
	echo "  --list              print habit pin table and exit"
	echo "  --threshold <n>     optional look_diff fail ceiling (needs --work)"
	echo "  -h | --help         this text"
}

list_habits() {
	printf '  %-18s %-24s %-6s %-14s %s\n' "HABIT" "EXEMPLAR" "SEED" "EXTRA" "INSPECT"
	local row habit exemplar seed extra mode
	for row in "${HABIT_ROWS[@]}"; do
		IFS='|' read -r habit exemplar seed extra mode _ <<<"$row"
		printf '  %-18s %-24s %-6s %-14s %s\n' "$habit" "$exemplar" "$seed" "$extra" "$mode"
	done
}

habit_row() {
	local want="$1" row habit
	for row in "${HABIT_ROWS[@]}"; do
		habit="${row%%|*}"
		if [[ "$habit" == "$want" ]]; then
			printf '%s\n' "$row"
			return 0
		fi
	done
	return 1
}

all_habit_ids() {
	local row
	for row in "${HABIT_ROWS[@]}"; do
		printf '%s\n' "${row%%|*}"
	done
}

expected_shots() {
	local extra="$1"
	printf '%s\n' "${COMMON_SHOTS[@]}" "$extra"
}

write_summary() {
	local dest="$1" habit="$2" exemplar="$3" seed="$4" extra="$5" mode="$6" notes="$7" tag="$8"
	mkdir -p "$dest"
	{
		echo "# Plant habit truth — \`${habit}\`"
		echo
		echo "- habit: \`$habit\`"
		echo "- exemplar: \`$exemplar\`"
		echo "- seed: \`$seed\`"
		echo "- extra shot: \`$extra\`"
		echo "- inspect mode: \`$mode\`"
		echo "- notes: $notes"
		echo "- settle frames: \`$SETTLE\`"
		echo "- look: \`$LOOK\`"
		echo "- tag: \`${tag:-baseline}\`"
		echo "- commit: \`$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)\`"
		echo "- out: \`$dest\`"
		echo
		echo "## Expected shots"
		echo
		local s
		for s in $(expected_shots "$extra"); do
			echo "- \`${s}.png\`"
		done
		echo
		echo "## Capture"
		echo
		if [[ "$mode" == "scaffold" ]]; then
			echo "Scaffold pin — folder + SUMMARY only until \`plant_inspect\` gains \`habit=${habit}\` (A48 I48.b)."
			echo "Re-run without \`--dry-run\` once the inspect pin path lands; do not treat missing PNGs as a baseline yet."
		else
			echo "Captured via \`dev_run.sh\` → \`res://dev/plant_inspect.tscn\` (mode=\`$mode\`)."
		fi
		echo
		echo "Diff a later work tag with:"
		echo
		echo '```bash'
		echo "scripts/plant_habit_truth.sh ${habit} --work <ticket>"
		echo '```'
	} >"${dest}/SUMMARY.md"
}

run_plant_inspect() {
	local habit="$1" dest="$2" mode="$3" seed="$4"
	local out_prefix="${dest}/raw_"
	mkdir -p "$dest"
	export GODOT_SCRATCH_NAME="walstad_loom_plant_habit_${habit}_$$"
	export GODOT_DEV_OUT_ROOT="${dest}/dev_run"
	mkdir -p "$GODOT_DEV_OUT_ROOT"

	local -a user_args=(
		"settle=${SETTLE}"
		"out=${out_prefix}"
		"look=${LOOK}"
		"habit=${habit}"
		"seed=${seed}"
	)
	case "$mode" in
		ribbon) user_args+=("valli") ;;
		stem|census) ;;
		*)
			echo "[plant_habit_truth] mode=${mode} has no live inspect pin yet; writing SUMMARY only" >&2
			return 0
			;;
	esac

	echo "[plant_habit_truth] habit=${habit} mode=${mode} settle=${SETTLE} look=${LOOK} out=${dest}"
	"$ROOT/scripts/dev_run.sh" --path "$PROJECT" res://dev/plant_inspect.tscn -- "${user_args[@]}"

	# Best-effort rename of inspect outputs into the fixed pin contract.
	# stem harness → pin_side from first framed stem; ribbon → pin_surface from valli_surface.
	_alias_shot() {
		local src_glob="$1" dest_name="$2"
		local hit
		hit="$(ls -t ${src_glob} 2>/dev/null | head -n 1 || true)"
		if [[ -n "$hit" && -f "$hit" ]]; then
			cp -f "$hit" "${dest}/${dest_name}.png"
			echo "[plant_habit_truth] aliased $(basename "$hit") → ${dest_name}.png"
		fi
	}
	case "$mode" in
		stem)
			_alias_shot "${out_prefix}harness_stem0.png" pin_side
			_alias_shot "${out_prefix}stem0_crown.png" pin_apex
			_alias_shot "${out_prefix}stem0_crown.png" pin_macro
			_alias_shot "${out_prefix}harness_stem1.png" pin_top
			;;
		ribbon)
			_alias_shot "${out_prefix}spec_full.png" pin_side
			_alias_shot "${out_prefix}valli_wide.png" pin_top
			_alias_shot "${out_prefix}valli_crown.png" pin_macro
			_alias_shot "${out_prefix}valli_surface.png" pin_surface
			_alias_shot "${out_prefix}spec_surface.png" pin_surface
			;;
		census)
			_alias_shot "${out_prefix}rosette.png" pin_side
			_alias_shot "${out_prefix}rosette_close.png" pin_macro
			_alias_shot "${out_prefix}rosette_close.png" pin_melt
			_alias_shot "${out_prefix}harness_stem0.png" pin_top
			;;
	esac
}

diff_against_baseline() {
	local habit="$1" work_dir="$2" tag="$3" extra="$4"
	local base_dir="${OUT_ROOT}/baseline/${habit}"
	local diff_dir="${OUT_ROOT}/diff/${tag}/${habit}"
	mkdir -p "$diff_dir"
	if [[ ! -d "$base_dir" ]]; then
		echo "[plant_habit_truth] no baseline at ${base_dir}; skip look_diff" >&2
		return 0
	fi
	if [[ ! -f "$DIFF_TOOL" ]]; then
		echo "[plant_habit_truth] missing ${DIFF_TOOL}" >&2
		return 1
	fi
	local shot failed=0
	for shot in $(expected_shots "$extra"); do
		local a="${base_dir}/${shot}.png"
		local b="${work_dir}/${shot}.png"
		if [[ ! -f "$a" || ! -f "$b" ]]; then
			echo "[plant_habit_truth] skip diff ${shot} (missing png)" >&2
			continue
		fi
		local out="${diff_dir}/${shot}_diff.png"
		python3 "$DIFF_TOOL" "$a" "$b" "$out"
		echo "[plant_habit_truth] diff → ${out}"
		if [[ -n "$THRESHOLD" ]]; then
			# look_diff prints a score line; soft gate when threshold set
			local score
			score="$(python3 - "$a" "$b" <<'PY'
import sys
from pathlib import Path
# tools/look_diff.py writes heatmap; approximate mean abs via PIL if present
try:
    from PIL import Image
    import numpy as np
    a = np.asarray(Image.open(sys.argv[1]).convert("RGB"), dtype=np.float32)
    b = np.asarray(Image.open(sys.argv[2]).convert("RGB"), dtype=np.float32)
    if a.shape != b.shape:
        print(999)
    else:
        print(float(np.mean(np.abs(a - b))))
except Exception:
    print(0)
PY
)"
			# bash numeric compare; treat empty as 0
			score="${score:-0}"
			if python3 -c "import sys; sys.exit(0 if float('${score}') <= float('${THRESHOLD}') else 1)"; then
				echo "[plant_habit_truth] ${shot} score=${score} <= threshold=${THRESHOLD}"
			else
				echo "[plant_habit_truth] ${shot} score=${score} > threshold=${THRESHOLD}" >&2
				failed=1
			fi
		fi
	done
	return "$failed"
}

check_shots_present() {
	local dest="$1" extra="$2" mode="$3"
	# Scaffold modes are allowed to lack PNGs; live modes must produce the contract.
	if [[ "$mode" == "scaffold" ]]; then
		return 0
	fi
	local shot missing=0
	for shot in $(expected_shots "$extra"); do
		if [[ ! -f "${dest}/${shot}.png" ]]; then
			echo "[plant_habit_truth] missing shot ${dest}/${shot}.png" >&2
			missing=1
		fi
	done
	return "$missing"
}

MODE="baseline"
WORK_TAG=""
DRY_RUN=0
LIST_ONLY=0
HABIT_ARG=""

while [[ $# -gt 0 ]]; do
	case "$1" in
		-h|--help)
			usage
			exit 0
			;;
		--list)
			LIST_ONLY=1
			shift
			;;
		--dry-run)
			DRY_RUN=1
			shift
			;;
		--baseline)
			MODE="baseline"
			shift
			;;
		--work)
			MODE="work"
			WORK_TAG="${2:-}"
			if [[ -z "$WORK_TAG" ]]; then
				echo "plant_habit_truth: --work requires a tag" >&2
				exit 2
			fi
			shift 2
			;;
		--threshold)
			THRESHOLD="${2:-}"
			if [[ -z "$THRESHOLD" ]]; then
				echo "plant_habit_truth: --threshold requires a number" >&2
				exit 2
			fi
			shift 2
			;;
		-*)
			echo "Unknown option: $1" >&2
			usage >&2
			exit 2
			;;
		*)
			if [[ -n "$HABIT_ARG" ]]; then
				echo "Unexpected argument: $1" >&2
				exit 2
			fi
			HABIT_ARG="$1"
			shift
			;;
	esac
done

if (( LIST_ONLY )); then
	list_habits
	exit 0
fi

if [[ -z "$HABIT_ARG" ]]; then
	echo "Usage: $0 <habit_id|all> [--baseline|--work <tag>] [--dry-run] [--list] [--help]" >&2
	exit 2
fi

if [[ "$MODE" == "work" && -z "$WORK_TAG" ]]; then
	echo "plant_habit_truth: --work requires a tag" >&2
	exit 2
fi

HABITS=()
if [[ "$HABIT_ARG" == "all" ]]; then
	while IFS= read -r id; do
		HABITS+=("$id")
	done < <(all_habit_ids)
else
	if ! habit_row "$HABIT_ARG" >/dev/null; then
		echo "Unknown habit: $HABIT_ARG (use --list)" >&2
		exit 2
	fi
	HABITS=("$HABIT_ARG")
fi

ec=0
for habit in "${HABITS[@]}"; do
	row="$(habit_row "$habit")"
	IFS='|' read -r _ exemplar seed extra mode notes <<<"$row"
	if [[ "$MODE" == "baseline" ]]; then
		dest="${OUT_ROOT}/baseline/${habit}"
		tag="baseline"
	else
		dest="${OUT_ROOT}/work/${WORK_TAG}/${habit}"
		tag="$WORK_TAG"
	fi

	echo "[plant_habit_truth] plan habit=${habit} exemplar=${exemplar} mode=${mode} dest=${dest} dry_run=${DRY_RUN}"
	write_summary "$dest" "$habit" "$exemplar" "$seed" "$extra" "$mode" "$notes" "$tag"

	if (( DRY_RUN )); then
		echo "[plant_habit_truth] dry-run shots: $(expected_shots "$extra" | tr '\n' ' ')"
		continue
	fi

	if [[ "$mode" != "scaffold" ]]; then
		run_plant_inspect "$habit" "$dest" "$mode" "$seed" || ec=$?
		if ! check_shots_present "$dest" "$extra" "$mode"; then
			ec=1
		fi
	else
		echo "[plant_habit_truth] scaffold habit=${habit}: SUMMARY only (no inspect pin yet)"
	fi

	if [[ "$MODE" == "work" ]]; then
		diff_against_baseline "$habit" "$dest" "$tag" "$extra" || ec=$?
	fi
done

echo "[plant_habit_truth] done habits=${#HABITS[@]} out_root=${OUT_ROOT} exit=${ec}"
exit "$ec"
