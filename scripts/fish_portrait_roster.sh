#!/bin/zsh
# Portrait the species library six at a time (BEAUTY_2000 #1091).
# Each batch writes its own frames under output/portraits/<batch>/.
# Pass --list to print the batches without opening a window.
# VISUAL_CAPTURE_LOOK is forwarded, so a batch can be shot in any look.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
KEYS="$(./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/print_species_keys.gd 2>/dev/null | awk 'NF==1 && $1 !~ /^\[/')"
if [[ -z "$KEYS" ]]; then
  echo "fish_portrait_roster: no species keys" >&2
  exit 1
fi
batch=()
n=0
idx=0
run=1
if [[ "${1:-}" == "--list" ]]; then
  run=0
fi
flush() {
  [[ ${#batch[@]} -eq 0 ]] && return
  local joined="${(j:,:)batch}"
  local out="$ROOT/output/portraits/batch_$(printf '%02d' $idx)"
  echo "batch $idx $joined"
  if [[ $run -eq 1 ]]; then
    mkdir -p "$out"
    VISUAL_CAPTURE_OUT="$out" \
    VISUAL_CAPTURE_ANGLES="${VISUAL_CAPTURE_ANGLES:-custom}" \
    VISUAL_CAPTURE_CAM="${VISUAL_CAPTURE_CAM:-0.0,-0.02,8.0,0.62}" \
    VISUAL_CAPTURE_SETTLE="${VISUAL_CAPTURE_SETTLE:-180}" \
    FISH_PORTRAIT_SPECIES="$joined" \
    FISH_PORTRAIT_SPACING="${FISH_PORTRAIT_SPACING:-1.6}" \
      ./scripts/dev_run.sh --path shaders-godot/godot-project res://dev/fish_portrait.tscn
  fi
  batch=()
  idx=$((idx + 1))
}
while IFS= read -r key; do
  [[ -z "$key" ]] && continue
  batch+=("$key")
  n=$((n + 1))
  if [[ $n -eq 6 ]]; then
    flush
    n=0
  fi
done <<< "$KEYS"
flush
echo "batches=$idx"
