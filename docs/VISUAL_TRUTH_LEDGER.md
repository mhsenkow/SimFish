# VISUAL_TRUTH_500 — Execution Ledger

Evidence log for [`VISUAL_TRUTH_500.md`](VISUAL_TRUTH_500.md). Every ticked item
records its capture or smoke verification path and a one-line verdict.

## Summary

- **Started:** 2026-12-09
- **Completed:** 5 / 500 (items 016, 003, 005, 008, 013)

## Entries

| Item | Title | Commit | Verification / Capture | Verdict |
|---|---|---|---|---|
| 016 | The ledger | `201b730` | `docs/VISUAL_TRUTH_LEDGER.md` created | Ledger ready for per-item evidence |
| 003 | Palette bypass pass | `11f6419` | `shader_check.gd` (51/51), `smoke_palette_bypass.gd` (8/8) | True no-quantize pass bound when `palette_enabled == false` |
| 005 | UI token smoke | `ffc08d9` | `smoke_ui_theme_tokens.gd` (1/1) | Baseline: 11 panels, 5 literal radii, 62 literal colors (report mode until #424) |
| 008 | Per-item diff ritual | `88cf5ed` | `bash -n scripts/visual_item_diff.sh` | Isolated capture + `tools/look_diff.py` wrapper ready |
| 013 | Form-detail tier | pending | `check_warnings.sh` (0 warnings) | `TankConfig.form_detail` (0–2) persisted, defaulted from `shader_perf_tier` |
