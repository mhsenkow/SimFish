#!/usr/bin/env bash
# Strict shader compile + include gate (QA-019).
#
# Why this wrapper exists: Godot's ResourceLoader.load() returns a non-null
# Shader even when a .gdshader fails to compile, so dev/shader_check.gd alone
# can exit 0 on syntax errors. This wrapper captures stderr and fails on ANY
# SHADER ERROR / Parse error / ERROR line, and validates all .gdshaderinc files
# (referenced + compile-checked via ephemeral wrapper shader if standalone).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT="$ROOT/shaders-godot/godot-project"
LOG="$(mktemp -t walstad_shaders.XXXXXX)"
trap 'rm -f "$LOG"' EXIT

set +e
"$ROOT/scripts/godot.sh" --headless --path "$PROJECT" \
	--script res://dev/shader_check.gd >"$LOG" 2>&1 </dev/null
rc=$?
set -e

grep -E '^\[shader_check\]' "$LOG" || true

# Verify all .gdshaderinc files are referenced by at least one .gdshader/.gdshaderinc
# and have balanced braces/includes.
python3 - "$PROJECT/shaders" <<'PY'
import re
import sys
from pathlib import Path

sh_dir = Path(sys.argv[1])
shaders = list(sh_dir.glob("*.gdshader"))
incs = sorted(sh_dir.glob("*.gdshaderinc"))
glsls = sorted(sh_dir.glob("*.glsl"))
all_text = "\n".join(p.read_text(errors="replace") for p in shaders + incs)
errors = []

for inc in incs:
    if inc.name not in all_text:
        errors.append(f"unreferenced shader include: {inc.name}")
    txt = inc.read_text(errors="replace")
    # Strip block comments and // line comments (without eating res:// URIs inside quotes)
    no_blk = re.sub(r"/\*.*?\*/", "", txt, flags=re.S)
    no_cmt = re.sub(r'(?<!:)//.*', "", no_blk)
    if no_cmt.count("{") != no_cmt.count("}"):
        errors.append(f"unbalanced braces in {inc.name}: {{={no_cmt.count('{')} }}={no_cmt.count('}')}")
    for m in re.finditer(r'#include\s+"([^"]+)"', no_cmt):
        rel = m.group(1).replace("res://shaders/", "")
        if not (sh_dir / rel).exists():
            errors.append(f"{inc.name}: missing #include target {m.group(1)}")

for glsl in glsls:
    txt = glsl.read_text(errors="replace")
    no_blk = re.sub(r"/\*.*?\*/", "", txt, flags=re.S)
    no_cmt = re.sub(r'(?<!:)//.*', "", no_blk)
    if no_cmt.count("{") != no_cmt.count("}"):
        errors.append(f"unbalanced braces in {glsl.name}: {{={no_cmt.count('{')} }}={no_cmt.count('}')}")
    if "#[compute]" not in txt:
        errors.append(f"{glsl.name}: missing #[compute] stage marker")
    if "void main()" not in no_cmt:
        errors.append(f"{glsl.name}: missing void main() entry point")

if errors:
    for e in errors:
        print(f"[check_shaders] FAIL {e}", file=sys.stderr)
    sys.exit(1)
print(f"[check_shaders] {len(incs)} .gdshaderinc includes + {len(glsls)} .glsl compute shaders verified")
PY

err_lines="$(grep -E '(SHADER ERROR|Shader compile error|Parse error|Failed loading resource: res://shaders/)' "$LOG" || true)"
if [[ $rc -ne 0 || -n "$err_lines" ]]; then
	echo "[check_shaders] FAILED (rc=$rc):" >&2
	if [[ -n "$err_lines" ]]; then
		printf '%s\n' "$err_lines" >&2
	else
		tail -40 "$LOG" >&2
	fi
	exit 1
fi

echo "[check_shaders] ok"
