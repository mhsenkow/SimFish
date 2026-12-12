#!/usr/bin/env bash
# Safely purge historical .scratch/ bloat and stale app_userdata scratch dirs (QA-013).
# Preserves helper scripts in .scratch/ and never touches live player saves.
#
# Usage:
#   scripts/clean_scratch.sh          # prune scratch projects/preflights, keep last 5 backups
#   scripts/clean_scratch.sh --all    # also clear save_backups and inventories
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRATCH="$ROOT/.scratch"
KEEP=5
if [[ "${1:-}" == "--all" ]]; then
	KEEP=0
fi

if [[ "$(uname -s)" == "Darwin" ]]; then
	APP_USERDATA_BASE="$HOME/Library/Application Support/Godot/app_userdata"
else
	APP_USERDATA_BASE="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata"
fi

prune_dir() {
	local d="$1"
	[[ -d "$d" ]] || return 0
	rm -rf "$d"
	mkdir -p "$d"
}

rotate_dir() {
	local dir="$1" keep="$2"
	[[ -d "$dir" ]] || return 0
	local items=()
	while IFS= read -r entry; do
		items+=("$entry")
	done < <(ls -1t "$dir" 2>/dev/null || true)
	local count=${#items[@]}
	if (( count > keep )); then
		for (( i = keep; i < count; i++ )); do
			rm -rf "${dir:?}/${items[$i]}" 2>/dev/null || true
		done
	fi
}

echo "[clean_scratch] pruning ephemeral project/preflight directories..."
prune_dir "$SCRATCH/smoke_projects"
prune_dir "$SCRATCH/projects"
prune_dir "$SCRATCH/preflight"
rotate_dir "$SCRATCH/save_backups" "$KEEP"
rotate_dir "$SCRATCH/inventories" "$(( KEEP * 2 ))"

if [[ -d "$APP_USERDATA_BASE" ]]; then
	find "$APP_USERDATA_BASE" -maxdepth 1 -type d \
		\( -name 'walstad_smoke_*' -o -name 'walstad_loom_dev_*' \) \
		-exec rm -rf {} + 2>/dev/null || true
fi

remaining="$(find "$SCRATCH" 2>/dev/null | wc -l | tr -d ' ')"
echo "[clean_scratch] done (remaining entries in .scratch/: $remaining)"
