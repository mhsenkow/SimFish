# vivarium-sim (`sim-rust/`)

> **Status: chemistry oracle — not wired into the game.**
> Decision: [ADR 003](../docs/adr/003-sim-rust-as-oracle.md)
> (supersedes [ADR 001](../docs/adr/001-sim-rust-reference.md)).
> Shared curve invariants: [docs/CHEMISTRY_ORACLE.md](../docs/CHEMISTRY_ORACLE.md).
> Doc map: [docs/INDEX.md](../docs/INDEX.md).

## What this is

An independent Rust model of the walstad loom nitrogen cycle (2D substrate
falling-sand + per-cell chemistry + nitrosomonas / nitrobacter). It exists so
the cycle the game *imitates* has a second, tested implementation.

The **shipping product** is GDScript chemistry in
`shaders-godot/godot-project/` (`water_chemistry.gd`, `substrate_grid.gd`).
This crate is **not** linked, loaded, or called by Godot. Do not treat Rust
constants as authoritative for the live sim without reconciliation.

| | Game (GDScript) | This crate (Rust) |
|---|---|---|
| Role | what players see | behavioural oracle |
| Spatial model | well-mixed compartment | 2D grid, per-cell fields |
| Bacteria | one `bacteria_colony` scalar | per-cell Nso + Nbc |
| Cross-check | curve shape only (N1–N4, O*, P*, D1) | same IDs in `chemistry.rs` tests |

The two models are **not** numerically comparable. Never assert them
cell-by-cell or value-by-value. Hold them jointly to **curve shape** — ammonia
falls, nitrite spikes then declines, nitrate accumulates — as pinned in
[CHEMISTRY_ORACLE.md](../docs/CHEMISTRY_ORACLE.md).

## Contributor face

- **Use this crate** to build intuition (`cargo run --example cycle`) and to
  keep oracle regressions failing CI.
- **Do not** block game features on Rust parity, wire it into Godot from this
  folder, or copy Rust rate constants into GDScript without an explicit
  reconciliation pass.
- **Wiring into Godot** (gdext / META #96) is deferred and needs its own ADR —
  the sketch at the bottom is aspirational only.

## Run the demo

```bash
cargo run --release --example cycle
```

Prints a 42-day fishless-cycle table:

```
 day |     NH3     NO2     NO3 |    O2     pH |     Nso     Nbc
--------------------------------------------------------------------
   0 |   1.305   0.024   0.263 |  6.65   7.09 |   143.7   135.8
   ...
  21 |   0.490   0.038   1.068 |  6.75   7.26 |    15.8     7.9
    > added a fish (ammonia bump)
  22 |   0.797   0.040   1.159 |  6.57   7.26 |   143.7    24.2
   ...
```

What the demo is showing:

- Day 0: tank dosed with ammonia; bacteria start growing.
- Days 1–7: nitrosomonas saturate the substrate surface; nitrobacter lags.
- Days 8–21: ammonia drifts down; nitrate accumulates; colonies settle.
- Day 21: a fish is added (ammonia bump). Nitrosomonas spike, then re-equilibrate —
  the cycle's "memory."

## Tests and CI

ADR 003 made the crate load-bearing: behaviour is pinned in
`src/chemistry.rs` (`mod tests`, including CHEMISTRY_ORACLE IDs N1–N4 / O* / P* / D1).
CI runs from the repo root workflow:

```bash
cd sim-rust
cargo fmt --check
cargo clippy -- -D warnings
cargo test --release
```

A behavioural regression fails CI. Compiling alone is not enough (that was the
ADR 001 failure mode).

## Modules

| File | Responsibility |
|---|---|
| `grid.rs` | Plain 2D grid, used by everything |
| `substrate.rs` | Falling-sand CA, substrate kinds, bacteria populations |
| `chemistry.rs` | Scalar fields; diffusion (sub-stepped); gas exchange; N-cycle; oracle tests |
| `world.rs` | Composes everything, `tick(dt)`, deterministic from seed |

## Known calibration TODOs

- **Reactions only fire on substrate cells with a water-cell neighbor** (top of
  the substrate bed). Real tanks host biofilm wherever O₂ reaches. A future
  "biofilm penetration" model would run reactions on cells above an O₂
  threshold deeper in the bed.
- **Rate constants are tuned for the demo window**, not absolute lab accuracy.
  Once bulk advection from flow is in, dial them back.

(Diffusion under-integration at large `dt` was the ADR 003 defect; it is fixed
via adaptive sub-steps in `chemistry.rs`. Do not re-open that as a known bug.)

## Orphan binary

`src/bin/vivarium_serve.rs` is an unused HTTP telemetry sketch — **not built
into the game and not part of the oracle contract**. Do not run it expecting
Godot integration; archive candidate (SYSTEMIC #46).

## Wiring into Godot (aspirational — not implemented)

Deferred per ADR 003 / META #96. If this crate ever becomes a native chemistry
backend, the sketch would be: `crate-type = ["cdylib"]` + `gdext`, exposing
something like:

```rust
World::new(width, height, seed) -> *mut World
World::tick(world, dt)
World::write_density_to_image(world, *mut u8)
World::write_chemistry_to_image(world, *mut u8)   // RGBA: R=tannins G=NH3 B=cloudiness A=O2
World::write_substrate_to_image(world, *mut u8)
```

Godot would own `ImageTexture` layers; shaders would read them. Until a new ADR
accepts that plan, treat this section as historical notes only.
