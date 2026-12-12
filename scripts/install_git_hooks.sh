#!/usr/bin/env bash
# Optional pre-commit hook installer (QA-049).
# Usage:
#   ./scripts/install_git_hooks.sh            # install pre-commit hook
#   ./scripts/install_git_hooks.sh --uninstall # remove managed pre-commit hook
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
HOOK_PATH="$REPO_ROOT/.git/hooks/pre-commit"
MARKER="# managed-by-iaquarium-qa-hook"

if [[ "${1:-}" == "--uninstall" ]]; then
  if [[ -f "$HOOK_PATH" ]] && grep -q "$MARKER" "$HOOK_PATH"; then
    rm -f "$HOOK_PATH"
    echo "[hooks] removed $HOOK_PATH"
  else
    echo "[hooks] no managed pre-commit hook found"
  fi
  exit 0
fi

if [[ ! -d "$REPO_ROOT/.git/hooks" ]]; then
  echo "[hooks] .git/hooks not found" >&2
  exit 1
fi

if [[ -f "$HOOK_PATH" ]] && ! grep -q "$MARKER" "$HOOK_PATH"; then
  echo "[hooks] existing custom $HOOK_PATH found; refusing to overwrite" >&2
  exit 1
fi

cat > "$HOOK_PATH" <<'EOF'
#!/usr/bin/env bash
# managed-by-iaquarium-qa-hook
set -euo pipefail
REPO_ROOT="$(git rev-parse --show-toplevel)"
exec "$REPO_ROOT/scripts/qa.sh" fast
EOF
chmod +x "$HOOK_PATH"
echo "[hooks] installed pre-commit hook -> ./scripts/qa.sh fast"
