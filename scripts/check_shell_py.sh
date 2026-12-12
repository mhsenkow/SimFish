#!/usr/bin/env bash
# Shell, Python, and data-schema static gate (QA-023 / SYSTEMIC #51, #62).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
fail=0

echo "[check_shell_py] bash -n on scripts/*.sh..."
sh_count=0
for s in "$ROOT"/scripts/*.sh "$ROOT"/scripts/supply_chain/*.sh; do
	[[ -f "$s" ]] || continue
	sh_count=$((sh_count + 1))
	if ! bash -n "$s"; then
		echo "[check_shell_py] FAIL bash -n: $s" >&2
		fail=1
	fi
done
echo "[check_shell_py] $sh_count shell scripts syntax-ok"

if command -v shellcheck >/dev/null 2>&1; then
	echo "[check_shell_py] shellcheck -S error..."
	if ! shellcheck -S error "$ROOT"/scripts/*.sh "$ROOT"/scripts/supply_chain/*.sh; then
		fail=1
	fi
else
	echo "[check_shell_py] (note) shellcheck not installed; skipped"
fi

echo "[check_shell_py] python3 -m py_compile..."
py_files=()
for p in "$ROOT"/tools/*.py "$ROOT"/scripts/*.py "$ROOT"/data-schemas/*.py; do
	[[ -f "$p" ]] && py_files+=("$p")
done
if (( ${#py_files[@]} > 0 )); then
	if ! python3 -m py_compile "${py_files[@]}"; then
		fail=1
	fi
	echo "[check_shell_py] ${#py_files[@]} python files syntax-ok"
fi

if command -v ruff >/dev/null 2>&1 && (( ${#py_files[@]} > 0 )); then
	echo "[check_shell_py] ruff check..."
	if ! ruff check "${py_files[@]}"; then
		fail=1
	fi
fi

if python3 -c "import jsonschema" >/dev/null 2>&1; then
	echo "[check_shell_py] data-schemas/validate.py..."
	if ! python3 "$ROOT/data-schemas/validate.py"; then
		fail=1
	fi
else
	echo "[check_shell_py] (note) jsonschema not installed locally; schema check runs in CI"
fi

exit "$fail"
