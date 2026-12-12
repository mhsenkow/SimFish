# Architecture decision records

Short, dated decisions that bind contributors. Read the **Status** column
first — a superseded ADR is historical context, not current policy.

## Index

| ADR | Status | Decision |
|---|---|---|
| [001-sim-rust-reference.md](001-sim-rust-reference.md) | **Superseded** by [003](003-sim-rust-as-oracle.md) | Originally: keep `sim-rust/` reference-only, no CI tests |
| [002-data-schemas-reference.md](002-data-schemas-reference.md) | Accepted | `data-schemas/` stays non-normative until wired |
| [003-sim-rust-as-oracle.md](003-sim-rust-as-oracle.md) | Accepted · **supersedes 001** | Keep `sim-rust/` as a tested chemistry oracle (not wired into Godot) |

### Supersession (001 → 003)

- **Do not follow ADR 001's CI clause.** ADR 003 replaced “no `cargo test` until
  revival” with a load-bearing oracle: fmt, clippy, and `cargo test --release` in CI.
- **Still follow ADR 001 / 003 shared policy:** GDScript chemistry is the product;
  Rust is not wired into Godot; Rust constants are not authoritative for the live
  sim without reconciliation.
- Prefer linking and citing **[ADR 003](003-sim-rust-as-oracle.md)** for `sim-rust/`
  fate. Keep [001](001-sim-rust-reference.md) only for the pre-oracle rationale.

## Related docs

| Doc | Why |
|---|---|
| [../INDEX.md](../INDEX.md) | Full documentation map |
| [../CHEMISTRY_ORACLE.md](../CHEMISTRY_ORACLE.md) | Shared nitrogen-cycle invariants (Rust ↔ GDScript) |
| [../../sim-rust/README.md](../../sim-rust/README.md) | Crate README (points at ADR 003) |
| [../../data-schemas/README.md](../../data-schemas/README.md) | Schema README (points at ADR 002) |
| [../SYSTEMIC_IMPROVEMENTS_IDEAS.md](../SYSTEMIC_IMPROVEMENTS_IDEAS.md) | #45 CI oracle (done), #46 `vivarium_serve`, #54 schema reconcile |
| [../META_ENGINEERING_IDEAS.md](../META_ENGINEERING_IDEAS.md) | #96 native gdext sim backend (future; needs its own ADR) |
| [../BROAD_DIRECTIONS_20.md](../BROAD_DIRECTIONS_20.md) | #9 content-as-data fate that drove ADR 003 |

## Conventions

- One decision per file: `NNN-kebab-topic.md`.
- Status line at the top: `Accepted` / `Superseded by NNN` / `Proposed`, plus date.
- When superseding, update **both** ADRs (old → points forward; new → `Supersedes`)
  and this index in the same change.
