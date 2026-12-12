#!/usr/bin/env bash
# Motion lint (CREATURE_MOTION_700 #115 / QA-021, QA-022). Two habits made
# creature motion depend on the frame rate or run on a global clock:
#
#   1. lerp(a, b, dt * k) smoothing: overshoots once dt*k > 1 and looks
#      different at 30, 60 and 144 Hz. Use MotionEase.damp() or
#      lerp(a, b, 1.0 - exp(-dt * k)).
#   2. sin(TIME * k) / cos(TIME * k) in fauna shaders: every animal on one
#      global clock, including sleeping and dead ones. Read per-instance phase.
#
# Dynamically discovers creature/fauna scripts and fauna shaders so new motion
# files cannot slip past the gate. Existing counts live in
# scripts/motion_lint_baseline.txt; update with --update after burning down.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJ="$ROOT/shaders-godot/godot-project"
BASELINE="$ROOT/scripts/motion_lint_baseline.txt"

discover_gd() {
	python3 - "$PROJ/scripts" <<'PY'
from pathlib import Path
import sys
d = Path(sys.argv[1])
prefixes = (
    "fish", "shrimp", "snail", "trumpet_snail", "wriggle_worm",
    "bristle_worm", "sea_cucumber", "tubifex_", "clam", "coral",
    "egg", "microfauna_", "hydra_", "hydrodynamics", "motion_",
)
found = []
for p in sorted(d.glob("*.gd")):
    if p.name.startswith("smoke_"):
        continue
    if any(p.name.startswith(pref) for pref in prefixes):
        found.append(f"scripts/{p.name}")
for f in found:
    print(f)
PY
}

discover_shaders() {
	python3 - "$PROJ/shaders" <<'PY'
from pathlib import Path
import sys
d = Path(sys.argv[1])
for p in sorted(list(d.glob("*fauna*.gdshader")) + list(d.glob("*fauna*.gdshaderinc"))):
    print(f"shaders/{p.name}")
PY
}

count() {
	local file="$1" kind="$2"
	[[ -f "$PROJ/$file" ]] || { echo 0; return; }
	if [[ "$kind" == lerp ]]; then
		perl -ne '$n++ if /lerpf?\(/ && /(?<!exp\(-)(?<![.\w])s?dt \* [0-9]/; END { print $n + 0, "\n" }' "$PROJ/$file"
	else
		grep -cE '(sin|cos)\(TIME' "$PROJ/$file" || true
	fi
}

current() {
	while IFS= read -r f; do
		[[ -z "$f" ]] && continue
		echo "lerp $f $(count "$f" lerp)"
	done < <(discover_gd)
	while IFS= read -r f; do
		[[ -z "$f" ]] && continue
		echo "time $f $(count "$f" time)"
	done < <(discover_shaders)
}

if [[ "${1:-}" == "--update" ]]; then
	current > "$BASELINE"
	echo "[motion_lint] baseline written: $BASELINE"
	exit 0
fi

[[ -f "$BASELINE" ]] || { echo "[motion_lint] missing $BASELINE (run with --update)" >&2; exit 2; }
fail=0
while read -r kind file n; do
	base="$(awk -v k="$kind" -v f="$file" '$1==k && $2==f {print $3}' "$BASELINE")"
	base="${base:-0}"
	if (( n > base )); then
		echo "[motion_lint] $file: $n frame-rate-dependent ${kind} uses (baseline $base)" >&2
		fail=1
	fi
done < <(current)
if (( fail )); then
	echo "[motion_lint] use MotionEase.damp() / 1.0 - exp(-dt * k), or a per-instance phase" >&2
	exit 1
fi
echo "[motion_lint] ok"
