#!/usr/bin/env bash
# PA-E03 / A44 — Plant accuracy smoke rollup harness.
#
# Runs the headless gate set for architecture / wildform (#40) / fern / crypt
# (rosette) / leaf lifecycle (#80) / dawn≫night growth (#200). Prefer this over
# ad-hoc --include filters when closing Wave E accuracy tickets.
#
# Usage:
#   scripts/plant_accuracy_smokes.sh
#   scripts/plant_accuracy_smokes.sh --list
#   scripts/plant_accuracy_smokes.sh fern crypt
#   scripts/plant_accuracy_smokes.sh --timeout 240 all
#   PLANT_ACCURACY_TIMEOUT=120 scripts/plant_accuracy_smokes.sh leaf growth200
#
# Exit 0 only when every selected gate PASS. Does not invent a parallel runner —
# each gate is a normal extends SceneTree smoke via scripts/godot.sh.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT="$ROOT/shaders-godot/godot-project"
GODOT="$ROOT/scripts/godot.sh"
SCRIPTS="$PROJECT/scripts"
TIMEOUT="${PLANT_ACCURACY_TIMEOUT:-180}"

# gate_id|script_basename|director_note
GATE_ROWS=(
	"architecture|smoke_plant_architecture.gd|Wave A architecture contracts"
	"wildform|smoke_plant_wildform.gd|NATURALISM #40 wildform / habit pairwise"
	"fern|smoke_fern_lifecycle.gd|PA-D04 / A10 fern honesty"
	"crypt|smoke_rosette_architecture.gd|PA-B03 / A03 crypt·sword rosette"
	"leaf|smoke_leaf_lifecycle.gd|NATURALISM #80 leaf phase + shed"
	"growth200|smoke_growth_wild.gd|NATURALISM #200 dawn≫night growth"
)

usage() {
	sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
	echo
	echo "Gates:"
	list_gates
}

list_gates() {
	printf '  %-14s %-36s %s\n' "GATE" "SCRIPT" "NOTE"
	local row id script note
	for row in "${GATE_ROWS[@]}"; do
		IFS='|' read -r id script note <<<"$row"
		printf '  %-14s %-36s %s\n' "$id" "$script" "$note"
	done
}

gate_row() {
	local want="$1" row id
	for row in "${GATE_ROWS[@]}"; do
		id="${row%%|*}"
		if [[ "$id" == "$want" ]]; then
			printf '%s\n' "$row"
			return 0
		fi
	done
	return 1
}

all_gate_ids() {
	local row
	for row in "${GATE_ROWS[@]}"; do
		printf '%s\n' "${row%%|*}"
	done
}

now_ms() {
	perl -MTime::HiRes=time -e 'printf "%.0f\n", time*1000'
}

# macOS-safe timeout (same approach as run_smokes.sh).
run_with_timeout() {
	local secs="$1"
	shift
	perl -e 'alarm shift @ARGV; exec @ARGV' "$secs" "$@"
}

run_gate() {
	local id="$1" script="$2" note="$3"
	local path="$SCRIPTS/$script"
	if [[ ! -f "$path" ]]; then
		echo "[plant_accuracy] FAIL gate=${id} missing ${script}" >&2
		return 1
	fi
	echo "[plant_accuracy] RUN  gate=${id} script=${script} — ${note}"
	local t0 t1 ec
	t0="$(now_ms)"
	set +e
	run_with_timeout "$TIMEOUT" "$GODOT" --headless --path "$PROJECT" \
		--script "res://scripts/${script}"
	ec=$?
	set -e
	t1="$(now_ms)"
	local ms=$((t1 - t0))
	if (( ec == 0 )); then
		echo "[plant_accuracy] PASS gate=${id} exit=0 ms=${ms}"
		return 0
	fi
	echo "[plant_accuracy] FAIL gate=${id} exit=${ec} ms=${ms}" >&2
	return "$ec"
}

LIST_ONLY=0
GATES=()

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
		--timeout)
			TIMEOUT="${2:-}"
			if [[ -z "$TIMEOUT" ]]; then
				echo "plant_accuracy_smokes: --timeout requires seconds" >&2
				exit 2
			fi
			shift 2
			;;
		all)
			while IFS= read -r gid; do
				GATES+=("$gid")
			done < <(all_gate_ids)
			shift
			;;
		-*)
			echo "Unknown option: $1" >&2
			usage >&2
			exit 2
			;;
		*)
			if ! gate_row "$1" >/dev/null; then
				echo "Unknown gate: $1 (use --list)" >&2
				exit 2
			fi
			GATES+=("$1")
			shift
			;;
	esac
done

if (( LIST_ONLY )); then
	list_gates
	exit 0
fi

if [[ ${#GATES[@]} -eq 0 ]]; then
	while IFS= read -r gid; do
		GATES+=("$gid")
	done < <(all_gate_ids)
fi

echo "[plant_accuracy] PA-E03 rollup gates=${#GATES[@]} timeout=${TIMEOUT}s project=${PROJECT}"
failed=0
passed=0
declare -a results=()

for gid in "${GATES[@]}"; do
	row="$(gate_row "$gid")"
	IFS='|' read -r _ script note <<<"$row"
	if run_gate "$gid" "$script" "$note"; then
		passed=$((passed + 1))
		results+=("PASS ${gid}")
	else
		failed=$((failed + 1))
		results+=("FAIL ${gid}")
	fi
done

echo "[plant_accuracy] summary passed=${passed} failed=${failed}"
for r in "${results[@]}"; do
	echo "  ${r}"
done

if (( failed > 0 )); then
	exit 1
fi
echo "[plant_accuracy] ALL GATES PASS"
exit 0
