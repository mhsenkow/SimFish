# VISUAL_TRUTH_500 — Execution Ledger

Evidence log for [`VISUAL_TRUTH_500.md`](VISUAL_TRUTH_500.md). Every ticked item
records its capture or smoke verification path and a one-line verdict.

## Summary

- **Started:** 2026-12-09
- **Completed:** 21 / 500 (§01 Foundations 20/20 complete + #060)

## Entries

| Item | Title | Commit | Verification / Capture | Verdict |
|---|---|---|---|---|
| 016 | The ledger | `201b730` | `docs/VISUAL_TRUTH_LEDGER.md` created | Ledger ready for per-item evidence |
| 003 | Palette bypass pass | `11f6419` | `shader_check.gd` (51/51), `smoke_palette_bypass.gd` (8/8) | True no-quantize pass bound when `palette_enabled == false` |
| 005 | UI token smoke | `ffc08d9` | `smoke_ui_theme_tokens.gd` (1/1) | Baseline: 11 panels, 5 literal radii, 62 literal colors (report mode until #424) |
| 008 | Per-item diff ritual | `88cf5ed` | `bash -n scripts/visual_item_diff.sh` | Isolated capture + `tools/look_diff.py` wrapper ready |
| 013 | Form-detail tier | `3e8f9c1` | `check_warnings.sh` (0 warnings) | `TankConfig.form_detail` (0–2) persisted, defaulted from `shader_perf_tier` |
| 010 | Procedural form-mesh helper | `a862571` | `check_warnings.sh` (0 warnings) | `FormMesh` superellipsoid/rounded_prism/torus_ring capped at 512 tris |
| 014 | Section baseline rows | `a862571` | `bash -n scripts/visual_truth_row.sh` | Fixed shot sets for §01–§14 via `dev_run.sh` |
| 018 | Stone generator scaffold | `a862571` | `check_warnings.sh` (0 warnings) | `StoneForm` 6-kind composite clusters + tank-seeded `family_params()` |
| 020 | Fish form spec sheet | `a862571` | `docs/FISH_FORM_SPEC.md` | 16-family silhouette proportion table tied to `fish.gd` fields |
| 006 | Nav icon bake path | `31dad33` | `dev/bake_nav_icons.gd` (20 PNGs), `check_warnings.sh` (0 warnings) | 20 36×36 white-on-transparent PNGs baked to `assets/ui/nav/` |
| 007 | Silhouette budget probe | `31dad33` | `dev/silhouette_probe.gd` (76 species, 46 under 10px) | VD #9 baseline table established |
| 011 | Fixture beam constants table | `31dad33` | `smoke_autoload_contract` (49/49), `shader_check` (51/51) | `LightingRig.FIXTURE_BEAMS` + `iaq_beam_penumbra` wired |
| 015 | One panel-chrome builder | `31dad33` | `check_warnings.sh` (0 warnings) | `PanelTheme.panel_card()` + `panel_card_body()` with `panel_chrome` meta |
| 004 | Form-review camera kit | `a9ecf95` | `check_warnings.sh` (0 warnings) | 4 form shots + `-- ortho` elevation mode in `dev/inspect.gd` |
| 009 | Half-voxel placement offsets | `a9ecf95` | `check_warnings.sh` (0 warnings) | `HALF_STEP`/`QUARTER_STEP` + `snap_subvoxel()` + `sub_offset` on `FaunaVoxelBuilder` |
| 012 | Scenario hero-framing table | `a9ecf95` | `check_warnings.sh` (0 warnings) | All 18 `SCENARIOS` carry `hero_cam` + `hero_cam_for()` |
| 019 | Wood cross-sections | `a9ecf95` | `smoke_driftwood_form.gd` (475/475), `check_warnings.sh` (0 warnings) | Octagonal chamfer shells gated by `form_detail` + tip cutoff |
| 002 | Analytic soft-shadow include | `5256027` | `shader_check.gd` (51/51), `check_warnings.sh` (0 warnings) | `soft_shadow.gdshaderinc` wired into `substrate_caustic.gdshader` |
| 017 | No flat beds | `5256027` | `smoke_substrate_bed.gd` (9/9), `check_warnings.sh` (0 warnings) | Default back-high grade from `slope_hint` when no `terrain_relief` preset |
| 001 | Surface slope field | pending | `smoke_water_surface_field.gd` (PASS), `smoke_autoload_contract` (PASS) | `SurfaceField` 128×72 RGBAF published as `iaq_surface_tex` at 10 Hz |
| 060 | Surface-field smoke | pending | `smoke_water_surface_field.gd` (PASS), `check_warnings.sh` (0 warnings) | Verifies publish, ranges, floater damping, outflow wedge |
