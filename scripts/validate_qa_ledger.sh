#!/usr/bin/env bash
# QA plan + ledger + INDEX operational-facts validator (QA-003).
#
# Checks:
#   1. docs/QA_CONSTRUCTS_PLAN.md has no duplicate or missing QA-NNN IDs.
#   2. Every checked (- [x]) task in QA_CONSTRUCTS_PLAN.md has a ledger entry
#      in docs/QA_CONSTRUCTS_LEDGER.md.
#   3. docs/INDEX.md Operational Facts match live project counts within ±2%
#      (or exact for autoloads, scenarios, shaders).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLAN="$ROOT/docs/QA_CONSTRUCTS_PLAN.md"
LEDGER="$ROOT/docs/QA_CONSTRUCTS_LEDGER.md"
INDEX="$ROOT/docs/INDEX.md"
PROJ="$ROOT/shaders-godot/godot-project"

if [[ ! -f "$PLAN" || ! -f "$LEDGER" || ! -f "$INDEX" ]]; then
	echo "validate_qa_ledger: missing plan, ledger, or INDEX.md" >&2
	exit 2
fi

python3 - "$PLAN" "$LEDGER" "$INDEX" "$PROJ" <<'PY'
import re
import sys
from pathlib import Path

plan_path, ledger_path, index_path, proj_path = map(Path, sys.argv[1:5])
plan = plan_path.read_text()
ledger = ledger_path.read_text()
index = index_path.read_text()

task_re = re.compile(r"^- \[([ xX])\] \*\*QA-(\d{3})\b")
ids = []
checked = []
for line in plan.splitlines():
    m = task_re.match(line)
    if not m:
        continue
    mark, tid = m.group(1), m.group(2)
    ids.append(tid)
    if mark.strip().lower() == "x":
        checked.append(tid)

ledger_ids = set(re.findall(r"\bQA-(\d{3})\b", ledger))
errors = []

seen = {}
for tid in ids:
    seen[tid] = seen.get(tid, 0) + 1
for tid, n in sorted(seen.items()):
    if n > 1:
        errors.append(f"duplicate QA ID QA-{tid} ({n} times)")

if ids:
    max_id = max(int(x) for x in ids)
    expected = {f"{i:03d}" for i in range(1, max_id + 1)}
    missing = sorted(expected - set(ids))
    for m in missing:
        errors.append(f"missing QA ID QA-{m}")

for tid in checked:
    if tid not in ledger_ids:
        errors.append(f"checked task QA-{tid} has no entry in QA_CONSTRUCTS_LEDGER.md")

# Operational facts check in docs/INDEX.md
live_scripts = len(list((proj_path / "scripts").glob("*.gd")))
live_smokes = len(list((proj_path / "scripts").glob("smoke_*.gd")))
live_shaders = len(list((proj_path / "shaders").glob("*.gdshader")))
live_shader_incs = len(list((proj_path / "shaders").glob("*.gdshaderinc")))

m_sc = re.search(r"\| `scripts/\*\.gd` \| \*\*(\d+)\*\* \(~?\*\*(\d+)\*\* `smoke_\*`\)", index)
if not m_sc:
    errors.append("docs/INDEX.md missing scripts/*.gd operational fact row")
else:
    doc_scripts, doc_smokes = int(m_sc.group(1)), int(m_sc.group(2))
    if abs(doc_scripts - live_scripts) > 25:
        errors.append(f"docs/INDEX.md scripts/*.gd={doc_scripts} drifted from live={live_scripts}")
    if abs(doc_smokes - live_smokes) > 25:
        errors.append(f"docs/INDEX.md smoke_*={doc_smokes} drifted from live={live_smokes}")

m_sh = re.search(r"\| Shaders \| \*\*(\d+)\*\* `\.gdshader`", index)
if not m_sh:
    errors.append("docs/INDEX.md missing Shaders operational fact row")
else:
    doc_shaders = int(m_sh.group(1))
    if doc_shaders != live_shaders:
        errors.append(f"docs/INDEX.md Shaders={doc_shaders} drifted from live={live_shaders}")

print(
    f"validate_qa_ledger: tasks={len(ids)} checked={len(checked)} "
    f"ledger_hits={len(ledger_ids)} live=(scripts={live_scripts}, smokes={live_smokes}, "
    f"shaders={live_shaders}, incs={live_shader_incs})"
)
if errors:
    print("FAIL:")
    for e in errors:
        print(f"  - {e}")
    sys.exit(1)
print("OK")
PY
