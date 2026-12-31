#!/usr/bin/env bash
# Thin resolver — prefer scripts/dev_run.sh for captures/probes/smokes.
#
# Isolation (HOLISTIC #001) lives in scripts/dev_run.sh so this file stays a
# pure Godot locator for CI and callers that already sandboxed themselves.
# When GODOT_ISOLATE=1 (default for interactive agent shells that export it),
# this re-enters through dev_run.sh once, then resolves the binary.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [[ "${GODOT_ISOLATE:-0}" == "1" && "${GODOT_VIA_DEV_RUN:-0}" != "1" ]]; then
	export GODOT_VIA_DEV_RUN=1
	exec "$ROOT/scripts/dev_run.sh" "$@"
fi

resolve_godot() {
	if [[ -n "${GODOT_BIN:-}" && -x "$GODOT_BIN" ]]; then
		echo "$GODOT_BIN"
		return 0
	fi
	local candidates=(
		"/Applications/Godot.app/Contents/MacOS/Godot"
		"$HOME/godot/Godot.app/Contents/MacOS/Godot"
		"$HOME/Applications/Godot.app/Contents/MacOS/Godot"
	)
	for c in "${candidates[@]}"; do
		if [[ -x "$c" ]]; then
			echo "$c"
			return 0
		fi
	done
	if command -v godot >/dev/null 2>&1; then
		command -v godot
		return 0
	fi
	echo "Godot not found. Set GODOT_BIN or install Godot.app." >&2
	return 1
}

GODOT="$(resolve_godot)"

# Headless --import / --export* still boot EditorNode and restore ScriptEditor
# tabs from .godot/editor/editor_layout.cfg. Dozens of open scripts makes that
# look like an infinite "open" loop at ~100% CPU. Clear tabs for the run only.
_should_clear_editor_tabs() {
	local headless=0 mode=0
	local a
	for a in "$@"; do
		case "$a" in
			--headless) headless=1 ;;
			--import|--export-release|--export-debug|--export-pack|--export) mode=1 ;;
		esac
	done
	(( headless && mode ))
}

_project_path_from_args() {
	local prev="" a
	for a in "$@"; do
		if [[ "$prev" == "--path" ]]; then
			echo "$a"
			return 0
		fi
		prev="$a"
	done
	echo "$ROOT/shaders-godot/godot-project"
}

_clear_editor_tabs_for_headless() {
	local project="$1"
	local layout="$project/.godot/editor/editor_layout.cfg"
	[[ -f "$layout" ]] || return 0
	_GODOT_LAYOUT_PATH="$layout"
	_GODOT_LAYOUT_BACKUP="$(mktemp "${TMPDIR:-/tmp}/godot_editor_layout.XXXXXX")"
	cp "$layout" "$_GODOT_LAYOUT_BACKUP"
	# Empty open script/shader lists; keep the rest of the layout intact.
	# -i.bak with no space works with both BSD (macOS) and GNU (CI) sed.
	sed -i.bak \
		-e 's/^open_scripts=.*/open_scripts=[]/' \
		-e 's/^open_shaders=.*/open_shaders=[]/' \
		"$layout"
	rm -f "$layout.bak"
	_restore_editor_tabs() {
		local ec=$?
		if [[ -n "${_GODOT_LAYOUT_BACKUP:-}" && -f "${_GODOT_LAYOUT_BACKUP}" && -n "${_GODOT_LAYOUT_PATH:-}" ]]; then
			# Prefer restoring the pre-run tabs; Godot may have rewritten layout.
			mv -f "$_GODOT_LAYOUT_BACKUP" "$_GODOT_LAYOUT_PATH" 2>/dev/null || true
		fi
		unset _GODOT_LAYOUT_BACKUP _GODOT_LAYOUT_PATH
		return "$ec"
	}
	trap _restore_editor_tabs EXIT
}

# The isolated project contains early user-directory settings and shares assets.
# Replace the caller's --path while preserving scene/script/user arguments.
if [[ -n "${GODOT_DEV_PROJECT:-}" ]]; then
	args=()
	while (( $# )); do
		if [[ "$1" == "--" || "$1" == "++" ]]; then
			args+=("$@")
			break
		elif [[ "$1" == "--path" ]]; then
			shift
			if (( $# == 0 )); then echo "--path requires a directory" >&2; exit 2; fi
			shift
		else
			args+=("$1")
			shift
		fi
	done
	if _should_clear_editor_tabs --headless "${args[@]}"; then
		# Isolated runs already pass --path via GODOT_DEV_PROJECT; still clear
		# tabs on the *real* project layout Godot reads through the symlink/copy.
		_clear_editor_tabs_for_headless "$GODOT_DEV_PROJECT"
	fi
	"$GODOT" --path "$GODOT_DEV_PROJECT" "${args[@]}"
	exit $?
fi

if _should_clear_editor_tabs "$@"; then
	_clear_editor_tabs_for_headless "$(_project_path_from_args "$@")"
	"$GODOT" "$@"
	exit $?
fi
exec "$GODOT" "$@"
