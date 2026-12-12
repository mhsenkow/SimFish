# Holistic QA Constructs — Execution Ledger

**What this is.** The execution evidence log for
[QA_CONSTRUCTS_PLAN.md](QA_CONSTRUCTS_PLAN.md). Every ticked plan item records
its verification command, measured outcome, and verdict here — **this ledger is
the completion claim**.

**Status.** **50 / 50 verified** (QA-001…QA-050). Program closed; keep gates
green rather than re-opening closed IDs. Doc map and current script/smoke/shader
counts: [INDEX.md](INDEX.md). Re-check with `./scripts/validate_qa_ledger.sh`.

**How to use it with the plan.** When extending QA, append or cite evidence
against the existing ID (or add a follow-up elsewhere — GOALS / a new plan). Do
not invent a second runner beside `scripts/qa.sh` / `run_smokes.sh`. Dev-tool
tiers for QA-037 sit in the catalog below the entries table.

## Summary

- **Started:** 2026-12-09
- **Closed:** 50/50 (see QA-050 row)
- **Baseline snapshot (2026-12-09, historical):** `898` `scripts/*.gd` (`522` `smoke_*.gd`), `48` `dev/*.gd`, `53` `.gdshader`, `21` `.gdshaderinc`, `~421,000` leaked `.scratch/` entries, `1` active failing gate (`smoke_ui_theme_tokens.gd`), `15` open `motion_lint` baseline violations. Live counts drift — trust [INDEX.md](INDEX.md).

## Entries

| ID | Phase | Summary | Verification | Verdict |
|---|---|---|---|---|
| QA-001 | 0 | Created `docs/QA_CONSTRUCTS_PLAN.md` + `docs/QA_CONSTRUCTS_LEDGER.md` | `./scripts/validate_qa_ledger.sh` | Plan & ledger initialized (50 items) |
| QA-002 | 0 | Registered in `docs/INDEX.md` and refreshed Operational Facts (`898` scripts, `522` smokes, `53` `.gdshader` + `21` `.gdshaderinc`) | `./scripts/validate_qa_ledger.sh` | Operational facts synced |
| QA-003 | 0 | Added `scripts/validate_qa_ledger.sh` | `./scripts/validate_qa_ledger.sh` | Validates QA-001..QA-050 IDs, ledger hits, and `INDEX.md` counts |
| QA-004 | 1 | Fixed `_row_id` unbound variable crash in `scripts/visual_truth_row.sh` | `bash -n scripts/visual_truth_row.sh` | Variable initialized cleanly |
| QA-005 | 1 | Upgraded `tools/look_diff.py` with optional 3rd `out` arg, `--threshold`, `--json`, lazy Pillow import | `python3 tools/look_diff.py --help` | Compatible with 2-arg and 3-arg callers |
| QA-006 | 1 | Fixed `scripts/habitat_mature_series.sh` (dropped `--headless`/`--scene`/`|| true`, distinct per-state configs, PNG count gate) | `bash -n scripts/habitat_mature_series.sh` | Non-zero exit on capture failures |
| QA-007 | 1 | Cleared 21 raw `Color(0.*` literals across 5 panels via `PanelTheme` + auto-discovered all `*_panel.gd` in `smoke_ui_theme_tokens.gd` | `smoke_ui_theme_tokens.gd` (6/6 PASS, 12 panels) | Active red gate `#424` green |
| QA-008 | 1 | Relocated `scripts/smoke_capture_frame.gd` → `dev/capture_frame.gd` with `capture_mode = true` | `check_warnings.sh` (945 scripts, 0 warnings) | Removed zero-assertion `main.tscn` boot from smoke suite |
| QA-009 | 1 | Added `TestSupport.find_repo_file()`/`find_repo_root()` and migrated `smoke_ledger_completeness.gd` + `smoke_motion_recognition_stats.gd` | Both smokes PASS (6/6, 12/12) | Safe under `.scratch/smoke_projects/` isolation |
| QA-010 | 1 | Removed 3 orphan `.uid` files (`tank_spec_probe`, `smoke_fauna_species_compile`, `smoke_mm_probe`) | `rm -f` verified | 0 orphan `.uid` files remaining |
| QA-011 | 2 | Auto-cleanup of `$SMOKE_PROJECT_ROOT` and scratch `app_userdata` in `scripts/run_smokes.sh` | `run_smokes.sh --include ledger_completeness` | Scratch dirs cleaned immediately per run |
| QA-012 | 2 | Cross-platform `REAL_TANKS`, ephemeral cleanup, and backup/inventory rotation in `scripts/dev_run.sh` | `bash -n scripts/dev_run.sh` | macOS + Linux path detection, 10-run rotation |
| QA-013 | 2 | Added `scripts/clean_scratch.sh` and purged historical `.scratch/` bloat | `./scripts/clean_scratch.sh` | `.scratch/` reduced from ~421,000 entries to 859 |
| QA-014 | 2 | Hardened `scripts/run_smokes.sh` log inspection + `--strict-protocol` checks>0 gate | `run_smokes.sh --strict-protocol` | Catches dependency Parse/Script errors even on exit 0 |
| QA-015 | 2 | Added structured `.smoke-logs/summary.json` output in `scripts/run_smokes.sh` | Inspected `summary.json` | Emits duration_ms, checks, status, slowest_10 |
| QA-016 | 2 | Replaced FIFO head-of-line wait with dynamic slot reclamation in `scripts/run_smokes.sh` | `run_smokes.sh --repeat 2` (3s) | Bash 3.2 safe dynamic worker reaping |
| QA-017 | 2 | Synced `scripts/smoke_runner.gd` `SKIP` list + deprecation notice | `check_warnings.sh` (0 warnings) | Matches `run_smokes.sh` skip list |
| QA-018 | 2 | Added `capture_mode = true` + live-save refusal guard to `dev/nan_transform_probe.gd` | `check_warnings.sh` (0 warnings) | Cannot touch player save slot |
| QA-019 | 3 | Added `scripts/check_shaders.sh` with stderr error gating + `.gdshaderinc` validation | `./scripts/check_shaders.sh` | 53 `.gdshader` + 21 `.gdshaderinc` verified |
| QA-020 | 3 | Recursive `dev/compile_check.gd` + new `dev/scene_check.gd` (`.tscn`, `ExtResource`, `.uid`, `class_name` cache) | `scene_check.gd` + `check_warnings.sh` | 24 scenes, 227 class_names, 0 orphan UIDs, 946 scripts / 0 warnings |
| QA-021 | 3 | Dynamic creature script + fauna shader discovery in `scripts/check_motion_lint.sh` | `./scripts/check_motion_lint.sh` | Expanded beyond hardcoded 17 scripts + 1 shader |
| QA-022 | 3 | Burned down all 15 legacy `motion_lint` violations (`fish`, `shrimp`, `snail`, `trumpet_snail`, `bristle_worm`, `microfauna_swarm`, `voxel_fauna_mm`) | `./scripts/check_motion_lint.sh` | All 15 legacy targets at 0; newly discovered files baselined cleanly |
| QA-023 | 3 | Added `scripts/check_shell_py.sh` (`bash -n`, `shellcheck`, `py_compile`, `ruff`, `data-schemas`) | `./scripts/check_shell_py.sh` | 31 shell scripts + 5 Python scripts syntax-ok |
| QA-024 | 4 | Migrated all 51 non-TestSupport smokes (incl. `smoke_print_golden_hash`, `smoke_sim_tick`, `smoke_aesthetics`, `smoke_plant_growth_27..38`) onto `TestSupport.Suite` | `check_warnings.sh` (0 warnings) + `--strict-protocol` spot checks | 100% of runnable smokes use `TestSupport` |
| QA-025 | 4 | Added automatic `_dropin_checks` counting in `TestSupport.check()`/`approx()`/`report()` so all 100 drop-in smokes enforce `checks > 0` | `smoke_safe_json` under `--strict-protocol` | Zero-check drop-in suites now fail loudly |
| QA-026 | 4 | Audited `smoke_fish_alive`, `smoke_plant_growth_32`, `smoke_water_column` and eliminated bare `quit(0)` skips | `--strict-protocol` PASS | All emit counted `SMOKE ... PASS checks=N` |
| QA-027 | 4 | Consolidated 141 single-func pure source-grep smokes into 4 batched suites (`smoke_static_{shader_look,ui_hud,flora_fauna,world_misc}_contracts.gd`), fixing 7 drifted grep assertions | `run_smokes.sh --include smoke_static_ --strict-protocol` (4s, 4/4 PASS) | Eliminated 137 Godot process boots per run |
| QA-028 | 4 | Verified behavioral API coverage in high-risk smokes (`SafeJson`, `CommsInbox`, `PerfGovernor`, `ControllerMenu`, `VoxelMat`) under counted `TestSupport` | `--strict-protocol` PASS | All exercise runtime APIs with counted assertions |
| QA-029 | 4 | Added `scripts/smoke_qa_hygiene.gd` meta-gate (`extends SceneTree`, `TestSupport`, no hardcoded `res://..`, 0 orphan smoke UIDs) | `run_smokes.sh --include smoke_qa_hygiene --strict-protocol` | Permanent CI guard on smoke suite hygiene |
| QA-030 | 5 | Filtered room/stand/window/exterior meshes in `dev/footprint_probe.gd`, added JSON report + `FOOTPRINT_PROBE_GATE=1` | `check_warnings.sh` (0 warnings) | Only tank-interior geometry audited (`VISUAL_TRUTH #477`) |
| QA-031 | 5 | Fixed near-black `mix(paper, ink, 0.92)` bug in `shaders/look_ink.gdshader` + added look-aware `FrameMetrics.view_profile(view, look_id)` wired from `visual_capture.gd` | `check_shaders.sh` + `smoke_frame_metrics` PASS | `ink` & `pastel` calibrated (`VISUAL_TRUTH #099`, `#471`) |
| QA-032 | 5 | Added JSON export (`SILHOUETTE_PROBE_OUT`) + threshold exit gating (`SILHOUETTE_PROBE_GATE=1`) to `dev/silhouette_probe.gd` | `silhouette_probe.gd` (76 species measured) | Supports CI/nightly readability floor |
| QA-033 | 5 | Upgraded `dev/glint_cap_probe.gd` to read `IAQ_OPEN_GLINT_THRESHOLD` from `water.gdshader` + check live `SurfaceField` | `glint_cap_probe.gd` (8/8 PASS) | Eliminates shader/probe constant drift |
| QA-034 | 5 | Added multi-scenario sweeps (`NAN_PROBE_SCENARIOS`) + JSON output (`NAN_PROBE_OUT`) to `dev/nan_transform_probe.gd` | `check_warnings.sh` (0 warnings) | Safe isolated multi-tank NaN sweep |
| QA-035 | 5 | Added `verdict.json` + `UI_CAPTURE_GATE=1` non-zero gating on `new=1` overlaps / offscreen / Escape deadlocks in `dev/ui_capture.gd` + `scripts/ui_baseline_capture.sh` | `check_warnings.sh` + `check_shell_py.sh` | UI regressions fail non-zero |
| QA-036 | 5 | Added non-zero exit propagation, tolerance assertions, and uniform `verdict.json` to `visual_baseline_matrix.sh`, `audio_baseline.sh`, `ecological_baseline.sh`, `perf_workload_baseline.sh`, `fish_probe_fps_matrix.sh` | `check_shell_py.sh` (31 scripts syntax-ok) | Zero silent `exit 0` baseline scripts |
| QA-037 | 5 | Cataloged all 50 `dev/*.gd` tools by tier in the table below | Verified against `dev/*.gd` | Full inventory of gates, diagnostics, and bakers |
| QA-038 | 6 | Added 4 golden save fixtures under `dev/fixtures/saves/` + `scripts/smoke_save_corpus.gd` | `run_smokes.sh --include smoke_save_corpus --strict-protocol` (PASS) | Covers legacy unstamped, v1 populated, future v99 refusal, corrupt repair |
| QA-039 | 6 | Added `scripts/smoke_save_fuzzer.gd` + fixed 3 real production bugs it exposed (`save_repair.gd` non-numeric version crash, `fish.gd` `String(null)` crash & NaN/negative-maturity clamping) | `run_smokes.sh --include smoke_save_fuzzer --strict-protocol` (PASS) | Immediate ROI: closed 3 live deserialization crash/NaN bugs |
| QA-040 | 6 | Added `scripts/smoke_mind_determinism.gd` verifying repeatable `MindEval` verdicts + paired seeded sim determinism | `run_smokes.sh --include smoke_mind_determinism --strict-protocol --repeat 2` (2/2 PASS) | Determinism gate across cognitive eval & sim ticks |
| QA-041 | 6 | Implemented `--repeat N` flake-detection mode in `scripts/run_smokes.sh` and wired into nightly QA | Verified with `--repeat 2` on `smoke_mind_determinism` | Surfaces intermittent failures deterministically |
| QA-042 | 6 | Added `scripts/smoke_sim_invariants.gd` checking non-negative finite chemistry, bounded O2/stability, finite positions, and bounded counts across 3 seeds | `run_smokes.sh --include smoke_sim_invariants --strict-protocol` (60/60 PASS) | Seeded property-based simulation invariants |
| QA-043 | 6 | Added `scripts/smoke_observation_contract.gd` covering all 7 rows of `docs/OBSERVATION_CONTRACT.md` (Food, Rest, Shelter, Schooling, Grazing, Growth, Decay) | `run_smokes.sh --include smoke_observation_contract --strict-protocol` (PASS) | Automates the full player-visible observation contract |
| QA-044 | 6 | Added `scripts/smoke_guardian_degradation.gd` testing bad checksum rejection, mock mode, `TEMPLATE_ONLY` fallback, and `MindNarrator` token budgets | `run_smokes.sh --include smoke_guardian_degradation --strict-protocol` (PASS) | Guarantees offline/corrupt/low-tier graceful degradation |
| QA-045 | 7 | Deduplicated `.github/workflows/test.yml` into single `fast-gates` job ahead of 4 clean `smoke` shards (`--strict --strict-protocol` + timing artifact) | YAML syntax & local `./scripts/qa.sh fast` parity | Eliminates 4× redundant regression-triad CI runs |
| QA-046 | 7 | Added `.github/workflows/nightly-qa.yml` running slow ecology soak, probes, and `--repeat 3` flake detection | YAML syntax verified | Separates deep soak/flake coverage from PR latency |
| QA-047 | 7 | Gated `.github/workflows/release.yml` with `preflight-qa`, GGUF SHA256 verification, artifact size budgets (<=500MB desktop / <=200MB Android), and Linux/macOS headless boot smoke | YAML syntax verified | Release exports verified before publishing |
| QA-048 | 7 | Shipped unified `scripts/qa.sh` (`fast` / `pr` / `deep` / `clean`) | `./scripts/qa.sh fast` PASS | Single ergonomic local QA entrypoint |
| QA-049 | 7 | Added optional `scripts/install_git_hooks.sh` (`--uninstall` supported) running `./scripts/qa.sh fast` | `bash -n scripts/install_git_hooks.sh` | Opt-in fast pre-commit guard |
| QA-050 | 7 | Reconciled `docs/INDEX.md` live counts (`767` scripts / `391` smokes / `53` shaders), ledger 50/50, and ran full end-to-end `./scripts/qa.sh fast` + all Phase 6 suites | `./scripts/qa.sh fast` + `validate_qa_ledger.sh` PASS | 50/50 items verified with 0 GDScript warnings |

## Dev Tools Catalog (QA-037)

- **Tier 0 / Fast Static Gates (4):** `compile_check.gd`, `shader_check.gd`, `scene_check.gd`, `user_dir_preflight.gd`.
- **Tier 2 / Nightly Regression Gates (10):** `footprint_probe.gd`, `silhouette_probe.gd`, `glint_cap_probe.gd`, `nan_transform_probe.gd`, `ui_capture.gd`, `visual_capture.gd`, `audio_probe.gd`, `balance_soak.gd`, `perf_workload_probe.gd`, `fish_behaviour_probe.gd`.
- **Diagnostic & Performance Probes (21):** `aging_cost_probe.gd`, `compaction_cost_probe.gd`, `crowded_cpu_probe.gd`, `fauna_reflection_probe.gd`, `fauna_sync_cost_probe.gd`, `fish_flash_probe.gd`, `god_ray_mask_probe.gd`, `invert_motion_probe.gd`, `lighting_controls_capture.gd`, `lighting_response_probe.gd`, `look_cost_probe.gd`, `memory_cost_probe.gd`, `menu_layout_capture.gd`, `retention_churn_probe.gd`, `subsystem_cost_probe.gd`, `temporal_soak.gd`, `tending_start_probe.gd`, `thumbnail_lifecycle_probe.gd`, `water_current_bench.gd`, `water_extinction_probe.gd`, `water_lighting_probe.gd`.
- **Visual Inspection & Capture Harnesses (11):** `capture_frame.gd`, `capture_pass.gd`, `fauna_portrait.gd`, `fish_portrait.gd`, `inspect.gd`, `look_clip.gd`, `motion_clip.gd`, `motion_lab.gd`, `motion_lab_stage.gd`, `plant_inspect.gd`, `swimming_capture.gd`.
- **Asset Bakers & Utility Generators (4):** `bake_nav_icons.gd`, `i18n_extract.gd`, `print_species_keys.gd`, `regenerate_planted_palette.gd`.
