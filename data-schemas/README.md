# walstad loom data schemas

> **Status: data-design reference — non-normative until wired.** See
> [docs/adr/002-data-schemas-reference.md](../docs/adr/002-data-schemas-reference.md)
> (SYSTEMIC #52). Doc map: [docs/INDEX.md](../docs/INDEX.md).
>
> The shipping Godot game defines species / plant / substrate data in GDScript
> (`species_library.gd`, `tank_config.gd` `SPECIES_LIBRARY`). These schemas and
> examples document an **intended** JSON-driven / moddable content path. They are
> **not** the live contract for game behavior. Example names
> (mudsifter, riverblade, …) are illustrative and may not match the in-game
> roster — reconciliation is backlog ([SYSTEMIC #54](../docs/SYSTEMIC_IMPROVEMENTS_IDEAS.md)).
> Activation (GDScript loader + treating this as the live contract) needs a
> follow-up ADR and a GOALS entry; do not treat this folder as drop-in mods today.

Three JSON Schemas + example data files describing the intended content format
for species, substrates, and hardscape.

| Schema | Files describe... | Examples |
|---|---|---|
| `plant.schema.json` | A plant species: L-system rules, nutrient demands, growth params, reproduction mode | `riverblade.json`, `crownleaf.json`, `spirevine.json` |
| `fauna.schema.json` | A fish/inverte species: genome ranges, behavior, lifecycle | `glassdart.json`, `mudsifter.json`, `spiralsnail.json` |
| `substrate.schema.json` | A substrate or hardscape kind: chemistry traits, visual palette indices | `aquasoil.json`, `lava_rock.json`, `seiryu_stone.json` |

## Why JSON (once wired)

Intended benefits if/when a loader ships — **not** current game capabilities:

- Hot-reloadable in dev: edit a value, restart the scene, see the effect.
- Modders can ship species packs without the full build chain.
- Easy to migrate later to TOML / RON / a binary format — the structure is the contract.

Until then, treat this tree as design notes + self-checked examples.

## Validation

Run the included validator locally:

```bash
pip install jsonschema
python3 validate.py
```

It walks every `examples/*.json`, picks the right schema based on a `kind`
discriminator, and prints any violations.

CI may also run `validate.py` so examples stay schema-valid. That is **example
hygiene only** — it does not activate a game loader or make these fields the
live species contract (ADR 002).

## Field naming

`snake_case` everywhere. Numeric ranges are `[min, max]` arrays. Vectors of
floats use plain arrays. Anything sampled from a range is named `*_range`;
anything fixed is named without the suffix.
