# ADR 001: Keep `sim-rust/` as reference-only

**Status:** Superseded by [ADR 003](003-sim-rust-as-oracle.md) · **Date:** 2026-06-28

> **Historical.** Current policy is [ADR 003](003-sim-rust-as-oracle.md):
> `sim-rust/` is a **tested chemistry oracle** in CI. The “no `cargo test`”
> consequence below is void. Clauses that still hold: not wired into Godot;
> Rust constants are not live-sim authority without reconciliation.

## Context

`sim-rust/` (~1.3k LOC) models Walstad nitrogen cycling in Rust with a falling-sand
substrate and diffusion chemistry. The shipping game runs chemistry in GDScript
(`water_chemistry.gd`, `substrate_grid.gd`, `sim_driver.gd`). At the time of this
ADR the crate was neither wired into Godot nor validated in CI.

## Decision

**Keep as reference — do not archive, do not wire into the game in the near term.**

- README and crate header state **reference prototype, not wired in**.
- Use `cargo run --example cycle` locally when calibrating chemistry intuition.
- Do **not** treat Rust constants as authoritative for the live sim without reconciliation.
- `vivarium_serve` binary remains undocumented/orphaned until explicitly archived or wired
  (see [SYSTEMIC #46](../SYSTEMIC_IMPROVEMENTS_IDEAS.md)).

## Consequences

- ~~No CI `cargo test` job until someone commits to reviving the crate
  ([SYSTEMIC #45](../SYSTEMIC_IMPROVEMENTS_IDEAS.md)).~~ **Superseded by ADR 003**
  (CI now runs fmt, clippy, and `cargo test --release`; see also
  [CHEMISTRY_ORACLE.md](../CHEMISTRY_ORACLE.md)).
- Future native backend work starts with a new ADR + binding plan, not silent drift
  ([META #96](../META_ENGINEERING_IDEAS.md)).
- Contributors should not block game features on Rust parity.

## Alternatives considered

1. **Archive to `archived/sim-rust/`** — rejected; the demo is still useful for cycle intuition.
2. **Revive + CI** — deferred; cost exceeds benefit while GDScript sim is the product.
