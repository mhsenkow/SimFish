# Holistic QA Constructs Plan

**What this is.** A 50-item director plan for hardening every QA construct in
**walstad loom**: smoke runner, static gates, probes, baseline harnesses,
`dev/` tools, and CI (`.github/workflows/`, `scripts/`, `smoke_*.gd`,
`frame_metrics.gd`). Stable IDs **QA-001…QA-050** across Phases 0–7.

**Status.** **50 / 50 done** — every checkbox below is closed. Completion
evidence and verification commands live in
[QA_CONSTRUCTS_LEDGER.md](QA_CONSTRUCTS_LEDGER.md) (that ledger is the claim;
checkboxes here mirror it). Doc map and live operational counts:
[INDEX.md](INDEX.md).

**How to use it.** Treat this as the shipped QA program map, not an open
backlog. Extend existing gates rather than inventing parallel runners. Re-validate
IDs, ledger backing, and INDEX facts with:

```bash
./scripts/validate_qa_ledger.sh
```

Local entrypoint: `./scripts/qa.sh` (`fast` / `pr` / `deep` / `clean`).

---

## Phase 0 — Durable QA Program Tracking

- [x] **QA-001** Create `docs/QA_CONSTRUCTS_PLAN.md` and `docs/QA_CONSTRUCTS_LEDGER.md` with explicit IDs and verification criteria.
- [x] **QA-002** Register QA plan + ledger in `docs/INDEX.md` and refresh drifted Operational Facts (`scripts/*.gd`, `smoke_*`, `.gdshader`, `.gdshaderinc`).
- [x] **QA-003** Add `scripts/validate_qa_ledger.sh` to check duplicate/missing QA IDs, ledger evidence for checked tasks, and `docs/INDEX.md` fact sync.

---

## Phase 1 — Immediate Broken Tools & Active Red Gates

- [x] **QA-004** Fix unbound variable crash in `scripts/visual_truth_row.sh` (`_run_id` initialized vs `_row_id` incremented under `set -u`).
- [x] **QA-005** Upgrade `tools/look_diff.py` CLI to accept optional 3rd output PNG path, `--threshold <float>` (non-zero exit on regression), and `--json`, fixing `scripts/visual_item_diff.sh` and `scripts/visual_truth_row.sh`.
- [x] **QA-006** Fix `scripts/habitat_mature_series.sh`: drop `--headless` and invalid `--scene`, stop swallowing errors via `|| true`, and configure distinct state hooks for `fresh`, `matured`, `biofilm`, `grazed_wipe`, and `disturbed`.
- [x] **QA-007** Fix `scripts/smoke_ui_theme_tokens.gd` active red gate (`VISUAL_TRUTH #424`): route the 21 raw `Color(0.*` literals in `chronicle_panel.gd`, `camera_views_panel.gd`, `settings_panel.gd`, `render_panel.gd`, and `sound_panel.gd` through `PanelTheme`, and auto-discover all `*_panel.gd` files (including `milestones_panel.gd`).
- [x] **QA-008** Retire/relocate `scripts/smoke_capture_frame.gd` out of `smoke_*` into `dev/capture_frame.gd` with `TankConfig.capture_mode = true` so `run_smokes.sh` no longer boots `main.tscn` with zero assertions and a broken relative output path.
- [x] **QA-009** Add `TestSupport.find_repo_root()` and migrate `smoke_ledger_completeness.gd` and `smoke_motion_recognition_stats.gd` off hardcoded `res://../../` paths that break inside `.scratch/smoke_projects/<run>/<script>/`.
- [x] **QA-010** Delete the 3 orphan `.uid` files (`dev/tank_spec_probe.gd.uid`, `scripts/smoke_fauna_species_compile.gd.uid`, `scripts/smoke_mm_probe.gd.uid`).

---

## Phase 2 — Sandbox Isolation, Scratch Hygiene & Runner Hardening

- [x] **QA-011** Auto-clean `$SMOKE_PROJECT_ROOT` and corresponding `app_userdata/walstad_smoke_*` directories in `scripts/run_smokes.sh` on exit (preserving on `KEEP_SCRATCH=1`).
- [x] **QA-012** Auto-clean `projects/$RUN_ID` and `preflight/$RUN_ID` in `scripts/dev_run.sh` on clean exit, rotate `save_backups/` and `inventories/` (keep last 10), and auto-detect cross-platform `REAL_TANKS` (macOS + Linux).
- [x] **QA-013** Add `scripts/clean_scratch.sh` and purge historical `.scratch/` bloat (~421k leaked files/symlinks).
- [x] **QA-014** Harden `scripts/run_smokes.sh` log inspection: fail on any `Parse Error:`, `SCRIPT ERROR:`, `Failed to load script`, or `Compile Error` in logs even when Godot exits 0, and enforce `SMOKE <name> PASS checks=<N>` (`N > 0`) under `--strict-protocol`.
- [x] **QA-015** Emit structured JSON run summary (`$LOGDIR/summary.json`) with per-script status, duration (ms), check count, and shard metadata in `scripts/run_smokes.sh`.
- [x] **QA-016** Replace FIFO head-of-line blocking pool in `scripts/run_smokes.sh` with dynamic slot reclamation so slow smokes never stall idle workers.
- [x] **QA-017** Sync `scripts/smoke_runner.gd` `SKIP` list (`smoke_gamepad_live.gd`, `smoke_joypad_probe.gd`, `smoke_tank_balance.gd`) and emit a deprecation notice pointing to `scripts/run_smokes.sh`.
- [x] **QA-018** Set `TankConfig.capture_mode = true` and live-save refusal guard in `dev/nan_transform_probe.gd` (audit all `dev/*.gd` loading `main.tscn`).

---

## Phase 3 — Static Analysis, Shader, Scene & Lint Gates

- [x] **QA-019** Add `scripts/check_shaders.sh` wrapping `dev/shader_check.gd` to capture stderr and fail on any `SHADER ERROR:` / `Parse error` / `ERROR:`, and validate all 21 `.gdshaderinc` files via ephemeral compilation + reference check.
- [x] **QA-020** Upgrade `dev/compile_check.gd` to scan recursively (including project-owned `addons/`) and add `dev/scene_check.gd` verifying every `.tscn` loads cleanly, has zero broken `ExtResource` paths, zero orphan `.uid` files, and fresh `class_name` cache.
- [x] **QA-021** Upgrade `scripts/check_motion_lint.sh` to dynamically discover creature/motion `.gd` scripts and fauna shaders rather than a frozen hardcoded list.
- [x] **QA-022** Burn down all 15 legacy frame-rate-dependent `lerp` and `TIME` shader violations in `scripts/motion_lint_baseline.txt` (`fish.gd`, `shrimp.gd`, `snail.gd`, `trumpet_snail.gd`, `bristle_worm.gd`, `voxel_fauna_mm.gdshader`) and lock the baseline at 0.
- [x] **QA-023** Expand static linting: add `scripts/check_shell_py.sh` (`bash -n`, `shellcheck` if present, `py_compile`, `ruff` if present, `data-schemas/validate.py`) and expand `gdlint` coverage in CI beyond 6 files.

---

## Phase 4 — Smoke Suite Consolidation, `TestSupport.Suite` Migration & Behavioral Upgrades

- [x] **QA-024** Migrate all 56 smokes not using `TestSupport` (including the 27 with legacy `_assert`/`_fail`) onto `TestSupport.Suite`.
- [x] **QA-025** Migrate all 100 smokes using check-uncounted drop-in `TestSupport.report(name, failed)` onto `TestSupport.Suite` so 100% of smokes enforce `checks > 0`.
- [x] **QA-026** Audit and remove silent skip-and-`quit(0)` paths in `smoke_fish_alive.gd`, `smoke_plant_growth_32.gd`, and `smoke_water_column.gd`.
- [x] **QA-027** Inventory and classify all 181 pure source-grep smokes into domain-batched static contract suites (`smoke_static_*_contracts.gd`), removing brittle comment assertions and cutting redundant Godot process boots.
- [x] **QA-028** Upgrade high-risk pure source-grep smokes (camera input, comms inbox, save fixtures, safe JSON, frame budget, controller coverage, mobile chrome, water column) into behavioral headless tests.
- [x] **QA-029** Add `scripts/smoke_qa_hygiene.gd` meta-gate enforcing `extends SceneTree`, `TestSupport.Suite`, no hardcoded `res://../../`, and no ad-hoc `_assert`/`_fail` across all `smoke_*.gd`.

---

## Phase 5 — Visual, Probe, Audio, Ecology & Performance Regression Gates

- [x] **QA-030** Fix `dev/footprint_probe.gd` (`VISUAL_TRUTH #477`): filter out room/stand/window/sky meshes, iterate across all tank shapes, emit JSON report, and exit non-zero on genuine tank overhang offenders.
- [x] **QA-031** Upgrade `scripts/frame_metrics.gd` `view_profile(view, look_id)` with per-look calibration overrides (`pastel`, `ink`, etc.) and fix the `ink` near-black rendering bug + audit `storybook` tween safety (`VISUAL_TRUTH #099`, `#471`).
- [x] **QA-032** Add `--gate` threshold + JSON output to `dev/silhouette_probe.gd` so readability regressions fail non-zero.
- [x] **QA-033** Upgrade `dev/glint_cap_probe.gd` to read `IAQ_OPEN_GLINT_THRESHOLD` from `res://shaders/water.gdshader` and validate `GlintBudget` against live `SurfaceField` state.
- [x] **QA-034** Support multi-scenario sweeps (`valli_jungle`, `reef`, `hex_jungle`) and JSON reporting in `dev/nan_transform_probe.gd`.
- [x] **QA-035** Gate `dev/ui_capture.gd` + `scripts/ui_baseline_capture.sh` to exit non-zero on `new=1` overlaps, offscreen panels, or Escape-chain deadlocks.
- [x] **QA-036** Gate all baseline shell wrappers (`visual_baseline_matrix.sh`, `audio_baseline.sh`, `ecological_baseline.sh`, `perf_workload_baseline.sh`, `fish_probe_fps_matrix.sh`) with strict tolerance assertions, non-zero exit on failure, and uniform `verdict.json` output.
- [x] **QA-037** Catalog all 48 `dev/*.gd` scripts by tier (gate / diagnostic / asset-baker) in `docs/QA_CONSTRUCTS_LEDGER.md` and prune or flag superseded probes.

---

## Phase 6 — Missing High-Value Behavioral & Resilience Suites

- [x] **QA-038** Add anonymized golden save corpus (`dev/fixtures/saves/`) and `smoke_save_corpus.gd` asserting every historical save version loads and migrates cleanly (`ENGINEERING_EXCELLENCE #60`).
- [x] **QA-039** Add `smoke_save_fuzzer.gd`: seeded JSON/dict/type/NaN/oversize/truncation fuzzing against `SaveManager` / `SafeJson` / entity `apply_save_dict` asserting graceful degradation with zero crashes (`ENGINEERING_EXCELLENCE #56`).
- [x] **QA-040** Add `smoke_mind_determinism.gd` asserting identical `MindCycle` + `MindEval` traces across repeated seeded runs (`ENGINEERING_EXCELLENCE #44`).
- [x] **QA-041** Add `--repeat N` flaky-test stress mode to `scripts/run_smokes.sh` (`ENGINEERING_EXCELLENCE #50`).
- [x] **QA-042** Add `smoke_sim_invariants.gd`: seeded property-based tests asserting non-negative chemistry/biomass, finite positions inside tank bounds, bounded entity counts, and nitrogen conservation (`ENGINEERING_EXCELLENCE #46`).
- [x] **QA-043** Add `smoke_observation_contract.gd` automating deterministic fixtures for all 7 rows of `docs/OBSERVATION_CONTRACT.md` (Food response, Rest, Shelter, Schooling, Grazing, Growth, Decay).
- [x] **QA-044** Add `smoke_guardian_degradation.gd` verifying `GuardianLlm` / `MindNarrator` / `AIDirector` under missing model, corrupt checksum, battery saver, and template-fallback modes (`ENGINEERING_EXCELLENCE #48`).

---

## Phase 7 — CI Restructuring, Release Verification & Local QA Ergonomics

- [x] **QA-045** Deduplicate `.github/workflows/test.yml`: split out a single `fast-gates` job (compile, scenes, shaders, warnings, motion lint, shell/py lint, gdlint, ledger check, static contracts) ahead of 4 clean `smoke` shards (`run_smokes.sh --shard i/4 --strict`).
- [x] **QA-046** Add `.github/workflows/nightly-qa.yml` running `--slow` ecology soaks, `nan_transform_probe`, `footprint_probe`, `silhouette_probe`, `fish_probe_fps_matrix`, `audio_baseline`, and `--repeat 3` flake detection.
- [x] **QA-047** Gate `.github/workflows/release.yml`: require fast-gates, add Linux/macOS exported-binary headless boot smoke (`ENGINEERING_EXCELLENCE #68`, `SYSTEMIC #58`), verify GGUF SHA256, and enforce per-platform artifact size budgets (`#67`).
- [x] **QA-048** Ship unified `scripts/qa.sh` (`fast` / `pr` / `deep` / `clean`) as the single local QA entrypoint.
- [x] **QA-049** Add optional `scripts/install_git_hooks.sh` pre-commit hook running `./scripts/qa.sh fast` (`ENGINEERING_EXCELLENCE #90`, `SYSTEMIC #63`).
- [x] **QA-050** Run full end-to-end verification across all tiers, reconcile `docs/QA_CONSTRUCTS_LEDGER.md` and `docs/INDEX.md`, and verify zero warnings / zero regressions.
