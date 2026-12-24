#!/usr/bin/env bash
# Headless smoke runner (BROAD_DIRECTIONS #10 / QA-011, QA-014..QA-016, QA-041).
#
# Features:
#   - runs N smokes in parallel (default: CPU count, capped at 8) using dynamic
#     slot reclamation (macOS Bash 3.2 safe), except timing-sensitive perf
#     smokes which run serially afterwards
#   - enforces a per-script timeout so one hang cannot wedge the suite
#   - supports CI sharding (--shard 2/4), filtering (--include), slow soaks
#     (--slow), strict baseline (--strict), strict TestSupport protocol
#     (--strict-protocol), and flake-detection repeats (--repeat N)
#   - fails on Parse Error / Compile Error / SCRIPT ERROR / Failed to load
#     script anywhere in a smoke's log, even when Godot exits 0
#   - emits machine-readable $LOGDIR/summary.json with per-script durations,
#     check counts, and status
#   - auto-cleans isolated scratch projects and app_userdata dirs on exit
#     (set KEEP_SCRATCH=1 to retain them for debugging)
#
# Usage:
#   scripts/run_smokes.sh                      # everything, auto parallelism
#   scripts/run_smokes.sh -j4 --timeout 120    # 4 jobs, 120s per script
#   scripts/run_smokes.sh --shard 1/4          # CI shard
#   scripts/run_smokes.sh --include save       # only smokes matching "save"
#   scripts/run_smokes.sh --slow               # ALSO run the slow soaks
#   scripts/run_smokes.sh --strict             # ignore smoke_baseline.txt
#   scripts/run_smokes.sh --strict-protocol    # require SMOKE ... PASS checks>0
#   scripts/run_smokes.sh --repeat 3           # run each selected smoke 3x
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="$ROOT/scripts/godot.sh"
PROJECT="$ROOT/shaders-godot/godot-project"
LOGDIR="${SMOKE_LOG_DIR:-$ROOT/.smoke-logs}"
BASELINE="$ROOT/scripts/smoke_baseline.txt"
SMOKE_RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)_$$"
SMOKE_PROJECT_ROOT="$ROOT/.scratch/smoke_projects/$SMOKE_RUN_ID"

if [[ "$(uname -s)" == "Darwin" ]]; then
	APP_USERDATA_BASE="$HOME/Library/Application Support/Godot/app_userdata"
else
	APP_USERDATA_BASE="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata"
fi

# Needs native extensions or physical hardware — never runnable in CI.
SKIP_ALWAYS=(
	smoke_runner.gd          # runs the others; would recurse
	smoke_llama_macos.gd     # needs the godot_llama extension built
	smoke_gamepad_live.gd    # asserts a physical pad is connected
	smoke_joypad_probe.gd    # same
)

# Correct but slow (ecology soaks). Excluded by default, run with --slow.
SKIP_SLOW=(
	smoke_tank_balance.gd
)

# Timing-sensitive: measure wall-clock, run serially after parallel batch.
SERIAL_ONLY=(
	smoke_perf_contract.gd
	smoke_perf_realtime.gd
	smoke_shader_perf.gd
	smoke_motion_topo_perf.gd
	smoke_frame_budget.gd
	smoke_colony_mind.gd
	smoke_plant_perf_budget.gd
)

JOBS="$( (command -v sysctl >/dev/null && sysctl -n hw.ncpu 2>/dev/null) || nproc 2>/dev/null || echo 4 )"
(( JOBS > 8 )) && JOBS=8
TIMEOUT=180
SHARD_I=1
SHARD_N=1
INCLUDE=""
RUN_SLOW=0
STRICT_PROTOCOL=0
REPEAT=1

while (( $# )); do
	case "$1" in
		-j*)               JOBS="${1#-j}"; shift ;;
		--jobs)            JOBS="$2"; shift 2 ;;
		--timeout)         TIMEOUT="$2"; shift 2 ;;
		--include)         INCLUDE="$2"; shift 2 ;;
		--slow)            RUN_SLOW=1; shift ;;
		--shard)           SHARD_I="${2%%/*}"; SHARD_N="${2##*/}"; shift 2 ;;
		--strict)          BASELINE=""; shift ;;
		--strict-protocol) STRICT_PROTOCOL=1; shift ;;
		--repeat)          REPEAT="$2"; shift 2 ;;
		-h|--help)         sed -n '2,28p' "$0"; exit 0 ;;
		*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
done

results_file="$(mktemp)"

cleanup() {
	rm -f "$results_file"
	if [[ "${KEEP_SCRATCH:-0}" != "1" ]]; then
		rm -rf "$SMOKE_PROJECT_ROOT" 2>/dev/null || true
		if [[ -d "$APP_USERDATA_BASE" ]]; then
			find "$APP_USERDATA_BASE" -maxdepth 1 -type d -name "walstad_smoke_${SMOKE_RUN_ID}_*" \
				-exec rm -rf {} + 2>/dev/null || true
		fi
	fi
}
trap cleanup EXIT

should_skip() {
	local name="$1" s
	for s in "${SKIP_ALWAYS[@]}"; do [[ "$name" == "$s" ]] && return 0; done
	if (( ! RUN_SLOW )); then
		for s in "${SKIP_SLOW[@]}"; do [[ "$name" == "$s" ]] && return 0; done
	fi
	return 1
}

now_ms() {
	perl -MTime::HiRes=time -e 'printf "%.0f\n", time*1000'
}

# macOS ships no coreutils `timeout`. perl's alarm is present everywhere and
# exits 142 on SIGALRM, which is how a hang is told apart from a failure.
run_one() {
	local script="$1"
	local iter="$2"
	local suffix=""
	(( REPEAT > 1 )) && suffix="_r${iter}"
	local stem="${script%.gd}${suffix}"
	local log="$LOGDIR/${stem}.log"
	local scratch_name="walstad_smoke_${SMOKE_RUN_ID}_${stem}"
	local test_project="$SMOKE_PROJECT_ROOT/${stem}"
	local t0 t1 dur_ms checks status reason
	t0="$(now_ms)"

	mkdir -p "$test_project"
	if ! python3 "$ROOT/scripts/prepare_dev_project.py" "$PROJECT" "$test_project" "$scratch_name"; then
		t1="$(now_ms)"
		echo "FAIL|$script|$iter|$((t1 - t0))|-1|isolation"
		return
	fi

	GODOT_DEV_PROJECT="$test_project" GODOT_VIA_DEV_RUN=1 perl -e 'alarm shift; exec @ARGV or exit 127' \
		"$TIMEOUT" "$GODOT" --headless --path "$PROJECT" \
		--script "res://scripts/$script" >"$log" 2>&1 &
	local pid=$!
	wait "$pid" 2>/dev/null
	local rc=$?
	t1="$(now_ms)"
	dur_ms=$((t1 - t0))

	# Clean per-script scratch immediately so large runs stay small on disk.
	if [[ "${KEEP_SCRATCH:-0}" != "1" ]]; then
		rm -rf "$test_project" "$APP_USERDATA_BASE/$scratch_name" 2>/dev/null || true
	fi

	checks="-1"
	local pass_line
	pass_line="$(grep -E '^SMOKE .* PASS' "$log" | tail -1 || true)"
	if [[ "$pass_line" =~ checks=([0-9]+) ]]; then
		checks="${BASH_REMATCH[1]}"
	fi

	status="PASS"
	reason="ok"
	if (( rc == 142 )); then
		status="TIMEOUT"
		reason="timeout_${TIMEOUT}s"
	elif (( rc != 0 )); then
		status="FAIL"
		reason="rc=${rc}"
	elif grep -qE '(Failed to load script|Parse Error:|Compile Error:|SCRIPT ERROR:)' "$log"; then
		status="FAIL"
		reason="script_error_in_log"
	elif (( STRICT_PROTOCOL )); then
		if [[ -z "$pass_line" ]]; then
			status="FAIL"
			reason="missing_testsupport_banner"
		elif [[ "$checks" == "-1" || "$checks" == "0" ]]; then
			status="FAIL"
			reason="zero_or_uncounted_checks"
		fi
	fi

	echo "${status}|${script}|${iter}|${dur_ms}|${checks}|${reason}"
}

is_serial_only() {
	local name="$1" s
	for s in "${SERIAL_ONLY[@]}"; do [[ "$name" == "$s" ]] && return 0; done
	return 1
}

is_baselined() {
	[[ -z "$BASELINE" || ! -f "$BASELINE" ]] && return 1
	grep -qxF "$1" <(grep -vE '^[[:space:]]*(#|$)' "$BASELINE")
}

mkdir -p "$LOGDIR"
rm -f "$LOGDIR"/*.log "$LOGDIR/summary.json" 2>/dev/null || true

# Collect, filter, shard.
all=()
while IFS= read -r path; do
	name="$(basename "$path")"
	should_skip "$name" && continue
	[[ -n "$INCLUDE" && "$name" != *"$INCLUDE"* ]] && continue
	all+=("$name")
done < <(find "$PROJECT/scripts" -maxdepth 1 -name 'smoke_*.gd' -print | sort)

selected=()
for i in "${!all[@]}"; do
	if (( i % SHARD_N == SHARD_I - 1 )); then
		selected+=("${all[$i]}")
	fi
done

par_group=()
ser_group=()
for script in ${selected[@]+"${selected[@]}"}; do
	if is_serial_only "$script"; then
		ser_group+=("$script")
	else
		par_group+=("$script")
	fi
done

array_count() { echo "$#"; }

total=$(array_count ${selected[@]+"${selected[@]}"})
par_count=$(array_count ${par_group[@]+"${par_group[@]}"})
ser_count=$(array_count ${ser_group[@]+"${ser_group[@]}"})
if (( total == 0 )); then
	echo "[smoke] nothing to run (include='$INCLUDE' shard=$SHARD_I/$SHARD_N)"
	exit 0
fi

echo "[smoke] $total scripts ($par_count parallel, $ser_count serial) · ${JOBS} jobs · ${TIMEOUT}s timeout · repeat=${REPEAT} · shard ${SHARD_I}/${SHARD_N}"
started=$(date +%s)

# Dynamic slot reclamation pool (Bash 3.2 safe): never blocks behind one slow job.
running_pids=()
reap_finished() {
	local still=() p
	for p in ${running_pids[@]+"${running_pids[@]}"}; do
		if kill -0 "$p" 2>/dev/null; then
			still+=("$p")
		else
			wait "$p" 2>/dev/null || true
		fi
	done
	running_pids=(${still[@]+"${still[@]}"})
}

for iter in $(seq 1 "$REPEAT"); do
	for script in ${par_group[@]+"${par_group[@]}"}; do
		while (( ${#running_pids[@]} >= JOBS )); do
			reap_finished
			(( ${#running_pids[@]} >= JOBS )) && sleep 0.05
		done
		run_one "$script" "$iter" >>"$results_file" &
		running_pids+=("$!")
	done
done
for p in ${running_pids[@]+"${running_pids[@]}"}; do
	wait "$p" 2>/dev/null || true
done

# Timing-sensitive ones, alone, on a quiet machine.
for iter in $(seq 1 "$REPEAT"); do
	for script in ${ser_group[@]+"${ser_group[@]}"}; do
		run_one "$script" "$iter" >>"$results_file"
	done
done

elapsed=$(( $(date +%s) - started ))

# Emit structured JSON summary (QA-015).
python3 - "$results_file" "$LOGDIR/summary.json" "$SHARD_I" "$SHARD_N" "$REPEAT" "$elapsed" <<'PY'
import json
import sys
from pathlib import Path

res_path, out_path = Path(sys.argv[1]), Path(sys.argv[2])
shard_i, shard_n, repeat, elapsed = map(int, sys.argv[3:7])
rows = []
for raw in res_path.read_text().splitlines():
    if not raw.strip():
        continue
    parts = raw.split("|", 5)
    if len(parts) != 6:
        continue
    status, script, it, dur, checks, reason = parts
    rows.append({
        "script": script,
        "iter": int(it),
        "status": status,
        "duration_ms": int(dur),
        "checks": int(checks),
        "reason": reason,
    })
summary = {
    "shard": f"{shard_i}/{shard_n}",
    "repeat": repeat,
    "elapsed_s": elapsed,
    "total_runs": len(rows),
    "passed": sum(1 for r in rows if r["status"] == "PASS"),
    "failed": sum(1 for r in rows if r["status"] == "FAIL"),
    "timed_out": sum(1 for r in rows if r["status"] == "TIMEOUT"),
    "slowest_10": sorted(rows, key=lambda r: r["duration_ms"], reverse=True)[:10],
    "results": rows,
}
out_path.write_text(json.dumps(summary, indent=2) + "\n")
PY

passed=$(grep -c '^PASS|' "$results_file" || true)
timedout=$(grep -c '^TIMEOUT|' "$results_file" || true)
total_runs=$(( total * REPEAT ))

# Split failures into NEW (gate-breaking) and KNOWN (baselined).
new_failures=()
known_failures=()
seen_new="|"
seen_known="|"
while IFS='|' read -r st script iter dur checks reason; do
	[[ -z "$script" ]] && continue
	if is_baselined "$script"; then
		if [[ "$seen_known" != *"|$script|"* ]]; then
			known_failures+=("$script")
			seen_known="${seen_known}${script}|"
		fi
	else
		if [[ "$seen_new" != *"|$script|"* ]]; then
			new_failures+=("$script ($reason)")
			seen_new="${seen_new}${script}|"
		fi
	fi
done < <(grep -E '^(FAIL|TIMEOUT)\|' "$results_file" || true)

# A baselined smoke that now PASSES on every repeat means the entry is stale.
fixed=()
seen_fixed="|"
while IFS='|' read -r st script iter dur checks reason; do
	[[ -z "$script" ]] && continue
	if is_baselined "$script" && [[ "$seen_known" != *"|$script|"* ]] && [[ "$seen_fixed" != *"|$script|"* ]]; then
		fixed+=("$script")
		seen_fixed="${seen_fixed}${script}|"
	fi
done < <(grep -E '^PASS\|' "$results_file" || true)

new_count=$(array_count ${new_failures[@]+"${new_failures[@]}"})
known_count=$(array_count ${known_failures[@]+"${known_failures[@]}"})
fixed_count=$(array_count ${fixed[@]+"${fixed[@]}"})

if (( new_count > 0 )); then
	echo
	for entry in ${new_failures[@]+"${new_failures[@]}"}; do
		script="${entry%% *}"
		echo "──── NEW FAILURE $entry ────"
		log_match="$(ls -t "$LOGDIR/${script%.gd}"*.log 2>/dev/null | head -1 || true)"
		if [[ -n "$log_match" ]]; then
			# The verdict first: a smoke that boots the whole game prints more
			# engine shutdown noise than the tail holds, which hid the reason.
			grep -E '^SMOKE .* FAIL|^  - |SCRIPT ERROR:|Parse Error:' "$log_match" | head -40 | sed 's/^/  /' || true
			echo "  ┄┄ end of log ┄┄"
			tail -25 "$log_match" | sed 's/^/  /'
		fi
		echo
	done
fi
if (( known_count > 0 )); then
	echo "[smoke] known failures (scripts/smoke_baseline.txt): ${known_failures[*]-}"
fi
if (( fixed_count > 0 )); then
	echo "[smoke] these are BASELINED BUT NOW PASSING — delete them from" >&2
	echo "[smoke] scripts/smoke_baseline.txt: ${fixed[*]-}" >&2
fi

echo "[smoke] ${elapsed}s: $passed passed, $new_count new failures, $known_count known, $timedout timed out (of $total_runs runs)"
echo "[smoke] logs: $LOGDIR (summary: $LOGDIR/summary.json)"
if (( new_count > 0 || fixed_count > 0 )); then
	exit 1
fi
exit 0
