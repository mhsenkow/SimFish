#!/usr/bin/env bash
# Static architecture & contract regression gates (v0.2.55 Item 38).
# Blocks regressions on:
#   1. Raw /root/<Autoload> lookups outside app_services.gd
#   2. Raw has_method("<SimGate.CONTRACT>") bypasses outside sim_gate.gd
#   3. Stray StyleBoxFlat.new() calls outside panel_theme.gd
#   4. GuardianLlm -> AIDirector reverse dependency cycle
#   5. File-size regression ceilings on carved modules (e.g. tank_config.gd)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPTS_DIR="$ROOT/shaders-godot/godot-project/scripts"

python3 - "$SCRIPTS_DIR" <<'PY'
import re
import sys
from pathlib import Path

scripts_dir = Path(sys.argv[1])
failures = []

AUTOLOADS = (
    "AppLog", "Localization", "TankSaves", "TankConfig", "SpeciesLibrary",
    "SteamService", "AIDirector", "GuardianLlm", "MusicContext",
    "UiTicker", "GamepadInput",
)
SIMGATE_METHODS = (
    "daylight", "irradiance", "query_plants_in_radius",
    "irradiance_at", "plants_at_capacity", "clamp_xyz_in_tank",
    "column_surface_y", "sample_flow", "effective_warmth_at", "is_inside_tank",
)
pat_autoload = re.compile(r"/root/(" + "|".join(AUTOLOADS) + r")\b")
pat_simgate = re.compile(r'has_method\(\s*"(' + "|".join(SIMGATE_METHODS) + r')"\s*\)')

for p in sorted(scripts_dir.glob("*.gd")):
    name = p.name
    if name.startswith("smoke_") or name.endswith("_test_stub.gd") or name.endswith("_test_ui_host.gd"):
        continue
    lines = p.read_text(errors="replace").splitlines()
    for i, ln in enumerate(lines, 1):
        code = ln.split("#", 1)[0]
        if name != "app_services.gd" and pat_autoload.search(code):
            failures.append(f"{name}:{i}: raw /root/<Autoload> lookup (use AppServices)")
        if name != "sim_gate.gd" and pat_simgate.search(code):
            failures.append(f"{name}:{i}: raw SimGate contract bypass (use SimGate.<method>)")
        if name != "panel_theme.gd" and "StyleBoxFlat.new()" in code:
            failures.append(f"{name}:{i}: raw StyleBoxFlat.new() (use PanelTheme.flat_box())")
        if name == "guardian_llm.gd" and "AIDirector" in code:
            failures.append(f"{name}:{i}: GuardianLlm must not reference AIDirector directly")

# File-size regression ceilings for carved files
ceilings = {
    "tank_config.gd": 2200,
}
for fname, max_loc in ceilings.items():
    fp = scripts_dir / fname
    if fp.exists():
        loc = len(fp.read_text(errors="replace").splitlines())
        if loc > max_loc:
            failures.append(f"{fname}: {loc} LOC exceeds regression ceiling {max_loc}")

if failures:
    print(f"[arch_gates] FAILED ({len(failures)} violation(s)):", file=sys.stderr)
    for f in failures[:30]:
        print(f"  - {f}", file=sys.stderr)
    sys.exit(1)

print("[arch_gates] ok (0 /root/<Autoload> lookups, 0 SimGate bypasses, 0 stray StyleBoxFlat, ceilings ok)")
PY
