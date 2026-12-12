#!/usr/bin/env bash
# Isolated Godot launcher for captures, probes, and smokes (HOLISTIC #001 / QA-012).
#
# Wraps scripts/godot.sh so a development run cannot mutate the player's real
# tank directory. Isolation uses a private project.godot with early user-data settings.
# Shared resources are symlinked; the real project configuration is never edited.
#
# Usage:
#   scripts/dev_run.sh --path shaders-godot/godot-project --headless --script res://dev/compile_check.gd
#   scripts/dev_run.sh res://dev/visual_capture.tscn
#   scripts/dev_run.sh --command ./scripts/run_smokes.sh  # one sandbox for all children
#   GODOT_ISOLATE=0 scripts/dev_run.sh ...   # escape hatch (not recommended)
#
# Environment:
#   GODOT_ISOLATE=1|0        default 1
#   GODOT_SCRATCH_NAME       custom_user_dir_name (default walstad_loom_dev_<run-id>)
#   GODOT_VERIFY_TANKS=1     hash real tanks before/after and fail on change (default 1)
#   DEV_RUN_KEEP_BACKUPS=10  number of save_backups / inventories to retain
#   KEEP_SCRATCH=0|1         set 1 to preserve scratch project/preflight after clean exit
#   GODOT_BIN                forwarded to godot.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="$ROOT/scripts/godot.sh"
PROJECT="$ROOT/shaders-godot/godot-project"
ISOLATED_PROJECT=""
PREFLIGHT=""
SAVE_BACKUP=""
SCRATCH_ROOT="$ROOT/.scratch"
INVENTORY_DIR="$SCRATCH_ROOT/inventories"

if [[ "$(uname -s)" == "Darwin" ]]; then
	APP_USERDATA_BASE="$HOME/Library/Application Support/Godot/app_userdata"
else
	APP_USERDATA_BASE="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata"
fi
REAL_TANKS="${GODOT_REAL_TANKS:-$APP_USERDATA_BASE/walstad loom/tanks}"

ISOLATE="${GODOT_ISOLATE:-1}"
VERIFY="${GODOT_VERIFY_TANKS:-1}"
KEEP_BACKUPS="${DEV_RUN_KEEP_BACKUPS:-10}"
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)_$$"
SCRATCH_NAME="${GODOT_SCRATCH_NAME:-walstad_loom_dev_${RUN_ID}}"
BEFORE_INV=""
AFTER_INV=""

mkdir -p "$SCRATCH_ROOT" "$INVENTORY_DIR"

inventory_tanks() {
	local out="$1"
	{
		echo "# tank inventory $RUN_ID"
		echo "path=$REAL_TANKS"
		if [[ -d "$REAL_TANKS" ]]; then
			(
				cd "$REAL_TANKS"
				find . -type f | LC_ALL=C sort | while IFS= read -r f; do
					sz=$(wc -c <"$f" | tr -d ' ')
					mt=$(stat -f '%m' "$f" 2>/dev/null || stat -c '%Y' "$f")
					hx=$(shasum -a 256 "$f" 2>/dev/null | awk '{print $1}' || sha256sum "$f" | awk '{print $1}')
					printf '%s\t%s\t%s\t%s\n' "$f" "$sz" "$mt" "$hx"
				done
			)
		else
			echo "(missing)"
		fi
	} >"$out"
}

prepare_isolated_project() {
	ISOLATED_PROJECT="$SCRATCH_ROOT/projects/$RUN_ID"
	mkdir -p "$ISOLATED_PROJECT"
	python3 "$ROOT/scripts/prepare_dev_project.py" "$PROJECT" "$ISOLATED_PROJECT" "$SCRATCH_NAME"
	export GODOT_DEV_PROJECT="$ISOLATED_PROJECT"
	echo "[dev_run] isolated project → $ISOLATED_PROJECT"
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

cleanup() {
	local ec=$?
	if (( VERIFY )) && [[ -n "$BEFORE_INV" && -f "$BEFORE_INV" ]]; then
		AFTER_INV="$INVENTORY_DIR/${RUN_ID}_after.txt"
		inventory_tanks "$AFTER_INV"
		local b a
		b="$(grep -v '^#' "$BEFORE_INV" | grep -v '^path=' | awk -F'\t' '{print $1"\t"$4}' | LC_ALL=C sort)"
		a="$(grep -v '^#' "$AFTER_INV" | grep -v '^path=' | awk -F'\t' '{print $1"\t"$4}' | LC_ALL=C sort)"
		if [[ "$b" != "$a" ]]; then
			echo "[dev_run] FAIL: real tank directory changed during isolated run" >&2
			echo "  before: $BEFORE_INV" >&2
			echo "  after:  $AFTER_INV" >&2
			echo "  recovery copy: $SAVE_BACKUP" >&2
			diff -u <(printf '%s\n' "$b") <(printf '%s\n' "$a") >&2 || true
			exit 1
		fi
		echo "[dev_run] tank inventory unchanged ($BEFORE_INV)"
	fi
	# Auto-clean ephemeral project/preflight dirs & rotate backups (QA-012).
	if [[ "${KEEP_SCRATCH:-0}" != "1" ]]; then
		[[ -n "$PREFLIGHT" ]] && rm -rf "$PREFLIGHT" 2>/dev/null || true
		if (( ec == 0 )); then
			[[ -n "$ISOLATED_PROJECT" ]] && rm -rf "$ISOLATED_PROJECT" 2>/dev/null || true
			if [[ "$SCRATCH_NAME" == walstad_loom_dev_* ]]; then
				rm -rf "$APP_USERDATA_BASE/$SCRATCH_NAME" 2>/dev/null || true
			fi
		fi
		rotate_dir "$SCRATCH_ROOT/save_backups" "$KEEP_BACKUPS"
		rotate_dir "$INVENTORY_DIR" "$(( KEEP_BACKUPS * 2 ))"
	fi
	exit "$ec"
}

trap cleanup EXIT

if (( ISOLATE )); then
	if (( VERIFY )); then
		BEFORE_INV="$INVENTORY_DIR/${RUN_ID}_before.txt"
		inventory_tanks "$BEFORE_INV"
		echo "[dev_run] inventoried real tanks → $BEFORE_INV"
	fi
	if [[ -d "$REAL_TANKS" ]]; then
		SAVE_BACKUP="$SCRATCH_ROOT/save_backups/$RUN_ID/tanks"
		mkdir -p "$(dirname "$SAVE_BACKUP")"
		cp -pR "$REAL_TANKS" "$SAVE_BACKUP"
	fi
	prepare_isolated_project
else
	echo "[dev_run] GODOT_ISOLATE=0 — using live user data (player tanks at risk)"
fi

export GODOT_DEV_SCRATCH_NAME="$SCRATCH_NAME"
if (( ISOLATE )); then
	PREFLIGHT="$SCRATCH_ROOT/preflight/$RUN_ID"
	mkdir -p "$PREFLIGHT"
	python3 - "$PREFLIGHT/project.godot" "$SCRATCH_NAME" <<'PYCFG'
import json, sys
from pathlib import Path
Path(sys.argv[1]).write_text('[application]\nconfig/name="walstad dev preflight"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name=' + json.dumps(sys.argv[2]) + '\n')
PYCFG
	GODOT_DEV_PROJECT="$PREFLIGHT" GODOT_VIA_DEV_RUN=1 "$GODOT" --headless --script "$PROJECT/dev/user_dir_preflight.gd"
fi
export GODOT_DEV_RUN_ID="$RUN_ID"
export GODOT_DEV_SCRATCH_NAME="$SCRATCH_NAME"
export GODOT_DEV_OUT_ROOT="${GODOT_DEV_OUT_ROOT:-$ROOT/output/dev_runs/$RUN_ID}"
mkdir -p "$GODOT_DEV_OUT_ROOT"

if [[ -z "${VISUAL_CAPTURE_OUT:-}" ]]; then
	export VISUAL_CAPTURE_OUT="$GODOT_DEV_OUT_ROOT/visual_capture"
fi

echo "[dev_run] out=$GODOT_DEV_OUT_ROOT"
export GODOT_VIA_DEV_RUN=1
set +e
if [[ "${1:-}" == "--command" ]]; then
	shift
	if (( $# == 0 )); then
		echo "[dev_run] --command requires a command" >&2
		exit 2
	fi
	"$@"
else
	"$GODOT" "$@"
fi
ec=$?
set -e
exit "$ec"
