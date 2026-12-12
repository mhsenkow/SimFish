#!/usr/bin/env bash
# Unified local QA entrypoint (QA-048).
# Usage:
#   ./scripts/qa.sh fast   # ~15s pre-commit / rapid feedback gate
#   ./scripts/qa.sh pr     # full PR parity (fast + full strict smoke suite)
#   ./scripts/qa.sh deep   # pr + slow ecology soak + probes + repeat flake checks
#   ./scripts/qa.sh clean  # prune stale .scratch and scratch app_userdata dirs
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$REPO_ROOT"

MODE="${1:-fast}"

run_fast() {
  echo "=== [qa:fast] 1/5 Shell, Python & QA ledger ==="
  ./scripts/check_shell_py.sh
  ./scripts/validate_qa_ledger.sh

  echo "=== [qa:fast] 2/5 Compile, zero GDScript warnings & scene integrity ==="
  # check_warnings.sh runs dev/compile_check.gd under --debug and fails on any
  # parse error or analyzer warning, avoiding a redundant second compile pass.
  ./scripts/check_warnings.sh
  ./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/scene_check.gd

  echo "=== [qa:fast] 3/5 Shaders & includes ==="
  ./scripts/check_shaders.sh

  echo "=== [qa:fast] 4/5 Motion lint ==="
  ./scripts/check_motion_lint.sh

  echo "=== [qa:fast] 5/5 QA hygiene & static contract suites ==="
  bash scripts/run_smokes.sh --include smoke_qa_hygiene --strict --strict-protocol
  bash scripts/run_smokes.sh --include smoke_static_ --strict --strict-protocol
  echo "=== [qa:fast] PASS ==="
}

run_pr() {
  run_fast
  echo "=== [qa:pr] Full headless smoke suite ==="
  bash scripts/run_smokes.sh --strict --strict-protocol
  echo "=== [qa:pr] PASS ==="
}

run_deep() {
  run_pr
  echo "=== [qa:deep] Probes & repeat flake checks ==="
  ./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/glint_cap_probe.gd
  ./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/silhouette_probe.gd >/dev/null
  bash scripts/run_smokes.sh --include smoke_mind_determinism --repeat 2 --strict --strict-protocol
  bash scripts/run_smokes.sh --include smoke_save_fuzzer --repeat 2 --strict --strict-protocol
  bash scripts/run_smokes.sh --slow --include smoke_tank_balance --timeout 420 --strict --strict-protocol
  echo "=== [qa:deep] PASS ==="
}

case "$MODE" in
  fast)  run_fast ;;
  pr)    run_pr ;;
  deep)  run_deep ;;
  clean) ./scripts/clean_scratch.sh ;;
  -h|--help)
    echo "Usage: $0 [fast|pr|deep|clean]"
    exit 0
    ;;
  *)
    echo "Unknown mode: $MODE (expected: fast, pr, deep, clean)" >&2
    exit 2
    ;;
esac
