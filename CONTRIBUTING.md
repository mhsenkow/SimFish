# Contributing to walstad loom

Thanks for helping. This repo is a **Godot 4.6** game (`shaders-godot/godot-project/`)
driven by a large idea-doc backlog. Read [AGENTS.md](AGENTS.md) once for layout and
naming (walstad loom / SimFish / iAquarium are the same project). Operational facts
(version, scenario count, script counts) live in [docs/INDEX.md](docs/INDEX.md).

## Setup

1. **Godot 4.6.3** (pinned in `scripts/supply_chain/manifest.env`; CI uses the same) —
   open `shaders-godot/godot-project/` in the editor, or run via `./scripts/godot.sh`
   (finds `/Applications/Godot.app` on macOS; set `GODOT_BIN` otherwise).
2. **Guardian in-process LLM (optional, desktop only)** — one-time install:
   ```bash
   ./scripts/install_godot_llama.sh   # cmake required on macOS: brew install cmake
   ./scripts/fetch_guardian_model.sh  # ~250MB GGUF for bundled/Steam builds
   ```
3. **Python tooling (optional)** — Steam store asset generator under `steam/store/`.
   Needs Pillow (`pip install pillow` or a local `.venv`). If that folder has a
   `requirements.txt`, prefer installing from it:
   ```bash
   cd steam/store && python3 -m venv .venv && source .venv/bin/activate
   pip install pillow   # or: pip install -r requirements.txt
   python generate_assets.py
   ```

## Verify before you claim done

Use **`./scripts/run_smokes.sh`** as the suite entrypoint (parallelism, per-script
timeouts, isolated user dirs, `scripts/smoke_baseline.txt`). Do **not** use
`smoke_runner.gd` for unattended runs — it has no timeout and can hang on soaks
(see [AGENTS.md](AGENTS.md)).

```bash
./scripts/run_smokes.sh                      # full suite (default parallelism)
./scripts/run_smokes.sh --include save       # substring filter
./scripts/run_smokes.sh --shard 1/4          # CI-style shard
./scripts/run_smokes.sh --slow               # also run excluded soaks
```

For a single subsystem, run one `extends SceneTree` smoke headless:

```bash
./scripts/godot.sh --headless --path shaders-godot/godot-project \
  --script res://scripts/smoke_tank_shapes.gd
```

If your change touches one subsystem, add or extend a smoke under `scripts/smoke_*.gd`
and exercise it headless. **Never name a helper `smoke_*`** — `run_smokes.sh` globs
and executes every match; helpers without `extends SceneTree` hang the suite
(name them `*_test_stub.gd` instead). Prefer [TestSupport](shaders-godot/godot-project/scripts/test_support.gd)
for new suites.

## How we pick work (idea-doc workflow)

Idea docs are the **spec** — implement them faithfully; do not redesign the backlog.
Full map: [docs/INDEX.md](docs/INDEX.md). Releases: [CHANGELOG.md](CHANGELOG.md).

**Six pillar director docs** (plus the master tracker):

| Doc | Focus |
|---|---|
| [docs/PLANT_IMPROVEMENT_IDEAS.md](docs/PLANT_IMPROVEMENT_IDEAS.md) | Flora / food web |
| [docs/SENTIENT_FISH_IDEAS.md](docs/SENTIENT_FISH_IDEAS.md) | Fish agency / memory |
| [docs/PLAYER_BOND_IDEAS.md](docs/PLAYER_BOND_IDEAS.md) | Keeper bond |
| [docs/META_ENGINEERING_IDEAS.md](docs/META_ENGINEERING_IDEAS.md) | Staff/principal swings |
| [docs/ENGINEERING_EXCELLENCE_IDEAS.md](docs/ENGINEERING_EXCELLENCE_IDEAS.md) | Architecture / CI |
| [docs/SYSTEMIC_IMPROVEMENTS_IDEAS.md](docs/SYSTEMIC_IMPROVEMENTS_IDEAS.md) | Supply chain / a11y |
| [docs/GOALS.md](docs/GOALS.md) | Shipped/backlog tracker (A–H) |

- **Foundations first** — each doc calls out a short “If … only does five” list and a
  sequencing note; build those before dependent items.
- **One idea at a time** — don’t batch a whole section in one pass.
- **Read the cited pointer** — ideas cite `file:line` and a diagnosis of what already
  exists. Line numbers may have drifted; match by **symbol name**.
- **Extend, don’t reinvent** — items marked shipped stay shipped.
- **Match house style** — same naming, comment density, and idioms as surrounding code.
- **Not new work:** [docs/archive/passes/](docs/archive/passes/) is historical only.
  Mega campaigns ([HOLISTIC_FINISHING_PLAN_400.md](docs/HOLISTIC_FINISHING_PLAN_400.md)
  + ledger) are separate from day-to-day pillar picking.

## Commits and PRs

- One focused commit per shipped idea; reference the doc + item number in the message.
- Mark shipped items in the idea doc (`- [ ]` → `- [x]`), mirroring [docs/GOALS.md](docs/GOALS.md).
- PRs should pass the GitHub **Smoke tests** workflow (`.github/workflows/test.yml` —
  headless smokes + targeted gdlint).

### Motion changes

A PR or commit that changes how a creature moves adds one line to its
description ([docs/CREATURE_MOTION_700.md](docs/CREATURE_MOTION_700.md) #116):

```
Motion: <principle tags> · <metric: name, before → after> · <clip: path or attachment>
```

That is: which principle it serves, which metric moved, and which clip shows it.
Capture clips through `scripts/dev_run.sh` and keep them under `output/` (not
committed). Pose and animation work must leave steering unchanged
(`smoke_motion_mind_parity`, `smoke_schooling_force_equivalence`); a deliberate
path change says so and names the re-baselined test. Details and examples are in
[docs/MOTION_REVIEW_PROTOCOL.md](docs/MOTION_REVIEW_PROTOCOL.md).

## Supply chain

Pinned versions and SHA256 hashes live in `scripts/supply_chain/manifest.env`
(Godot **4.6.3-stable**, Guardian GGUF, godot_llama). Update that file when bumping
Godot, godot_llama, or the Guardian GGUF.

## Non-Godot code (reference only)

- `sim-rust/` — chemistry **oracle** crate; **not wired into the game**. ADR 001
  (reference-only) is superseded by
  [docs/adr/003-sim-rust-as-oracle.md](docs/adr/003-sim-rust-as-oracle.md).
- `data-schemas/` — intended mod format; **not consumed by the game yet**. See
  [docs/adr/002-data-schemas-reference.md](docs/adr/002-data-schemas-reference.md).

## Big / architectural items

For `L`-effort ideas (decision-arbitration layer, webcam vision, local-LLM tiers), write a
short plan and confirm before large changes. Keep the base app under ~500MB; larger models
ship as opt-in downloads, not baked into every build.

## Definition of done

See [docs/ENGINEERING_CREED.md](docs/ENGINEERING_CREED.md). Archived point-in-time
pass notes live under [docs/archive/passes/](docs/archive/passes/) — historical
only, not a spec for new work.
