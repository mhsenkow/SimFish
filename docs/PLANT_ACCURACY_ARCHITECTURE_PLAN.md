# Plant Accuracy — Architecture Engine Plan

*Aggregated 2026-12-12 from the 50-agent research/planning swarm
(`docs/plant_accuracy_swarm/packets/`).*
**Status: IMPLEMENT SWARM COMPLETE** (2026-12-12). Spine `PA-*` tickets shipped;
freeze leftovers named in [`PA_E05_FREEZE_CHECKLIST.md`](plant_accuracy_swarm/PA_E05_FREEZE_CHECKLIST.md).
Verify: `scripts/plant_accuracy_smokes.sh` + `dev/compile_check.gd`.

## 1. North star

Grow and produce plants from **nature-accurate architecture rules** — habit,
meristem behavior, phyllotaxis, rhizome/stolon strategy, and physiology-driven
plasticity — without rebuilding the shipped plant stack
(`plant.gd` MultiMesh bake, tropism #1, leaf lifecycle #41, mutate #361,
ecology adapter, succession ledger).

Director docs remain canonical:
[PLANT_IMPROVEMENT_IDEAS.md](PLANT_IMPROVEMENT_IDEAS.md),
[PLANT_SYSTEMS_50_IDEAS.md](PLANT_SYSTEMS_50_IDEAS.md),
[PLANT_NATURALISM_1000_IDEAS.md](PLANT_NATURALISM_1000_IDEAS.md).
This plan **sequences** open work; it is not a fourth backlog.

Assignable tickets:
[plant_accuracy_swarm/IMPLEMENT_SWARM_PACKETS.md](plant_accuracy_swarm/IMPLEMENT_SWARM_PACKETS.md)
(≤40 `PA-*` tickets). Deps:
[packets/46_plan_dependency_graph.md](plant_accuracy_swarm/packets/46_plan_dependency_graph.md).

## 2. Non-goals (already shipped — consume, don’t rebuild)

| Shipped | Why leave alone |
|---|---|
| Tropism field (#1), leaf lifecycle (#41), soft-min Liebig (#11), warm-start starch (#12) | Substrate exists; extend inputs/consumers only |
| Mutate (#361), lineage registry (#441), capacity caps (#601) | Reproduction/genetics rails live |
| Floater v2 (GOALS G1–G50), VT #273 carpet lattice, REAL_TANK #119–120 runners | Extend around them |
| Rhizome segment crawl, crown helpers, ribbon MultiMesh, plantlets tip buds | Retarget gates / honesty — don’t fork classes |
| SYSTEMS render scale (#14–#26 foliage batching, etc.) | Perf room already bought |

**Shape-plant policy (A30):** absorb Branch/Spiral into habit modules on
`Plant`+`PlantSkeleton`; promote cattail as emergent reed; keep
`FloatingPlant` / `LilyPad` as separate surface hosts (A31/A42).

## 3. Habit production grammar

Every `real_species_library` entry resolves to one primary **habit**
(`growth_habit` on genome; legacy `is_carpet` / `is_epiphyte` remain one-cycle mirrors):

| Habit | Exemplars | Engine today | Target | Packets |
|---|---|---|---|---|
| `stem` | Rotala, Ludwigia, Alternanthera | Plant + skeleton | Apical dominance, cuttings, topping fork | A04, A05, A38 |
| `rosette` | Cryptocoryne, Echinodorus | leaf_form heuristic | Zero-internode crown, buried runners, heart recovery | A03, A37 |
| `rhizome_epiphyte` | Anubias, Buce | shared `_extend_rhizome` | Node graph, tip leaves, burial rot, guild profiles | A01, A02, A26, A39 |
| `fern` | Java fern, Bolbitis | epi + tip buds + fake stolons | Spore enrich, tip plantlets, rhizome division | A10, A41 | ✅ PA-D04 (spore enrich, kill stolons, tip plantlets + sori) |
| `carpet` | Monte Carlo, HC, Glosso | vertical pads + #273 links | Creeping stems, node roots, CO₂ habit | A06, A40 |
| `ribbon` | Vallisneria, Dwarf Sag | surface runners | Basal meristem, torsion, buried stolons | A07, A11 |
| `moss` | Taxiphyllum, Vesicularia | epi templates | MossPad multi-tip (no skeleton) | A09, A41 |
| `floater` | Lemna, Salvinia, Riccia | FloatingPlant v2 | Morph-true roots/division | A13, A42 |
| `pad` | Lily / Nymphoides | LilyPad décor | Rhizome units, depth petiole | A12, A42 |
| `emergent` | Cattail | CattailPlant stalk | Culm stand + waterline hinge | A14, A30 |

## 4. Schema & contracts (Wave A)

Genome keys (A22 / A36) — additive zero-effect defaults:

- `growth_habit` · `sympodial` · `internode_len` · `branch_prob` · `twist_per_node`
- Existing: phyllotaxis, `ls_*`, auxin/etiolation, `repro_mode` (already shipped)

Save/lineage (A35): one closed PlantGenome funnel — stop treating incomplete
`init_params` as schema; persist skeleton node lengths + rhizome curl/seg count.

Species library (A43): pins before numbers — habit, phyllotaxis, repro_mode,
then tropism weights / internode once consumers exist.

Physiology (A17 / A34 / **PA-A07**): soft-min stays; strip light/CO₂/shade/temp
from pre-softmin `nutrient_mult` so architecture isn’t starved by Cause B crawl.

## 5. Morphogenesis kernel

`tick` builds growth credit → `_grow_one` spends one **node package**
(tropism → placement → leaf bake → height++). Genome drives form/rates/phyllotaxis
class; spacing and most L-system knobs were schema-only — wire consumers, don’t
replace MultiMesh bake (A21).

Habit modules decide *next placement*; host owns tick, bake, save (A30).
Skeleton: per-node length history (A23). L-system: fork-prob honesty + auxin gate;
grammar stays rare sport (A24).

## 6. Habit engine chapters (summary)

| Habit | First implement move | Defer |
|---|---|---|
| Stem | Data pins + auxin/scissors on Plant+Skeleton | BranchPlant merge |
| Rosette | Category gate → compressed crown + buried runners | New subclass |
| Rhizome epi | Unify segment builder + guilds + apex leaves | Full division UI first |
| Fern | `REPRO_SPORE` enrich; kill stolons; tip plantlets | Moss merge |
| Carpet | CO₂ habit → creeping builder → node roots | Umbilical sever polish |
| Ribbon | Species twist → bury/arc stolons → intercalary | Wedding peduncle |
| Moss | `architecture_class=moss` MossPad | Vascular height stack |
| Floater/Pad | Keep 3 hosts; rename collision; depth petiole | tiger_lotus bridge |
| Emergent | Waterline hinge + dried heads before multi-culm | Mid-tank Plant merge |

## 7. Plasticity & environment

- Internode × `_light_avg` + per-node memory (#3/#31/#197)
- Overtopping / bushiness (#16/#12); heterophylly data packs (#46/#51) — hooks exist
- Tropism enrich local samples (#13/#164–166) — don’t rebuild #1
- Allelopathy: fill species strengths (defaults 0); crown contact #36 later (A18)
- Walstad: genome feeder/succession tags → one maturity→form bridge before #696 (A19/A32)

## 8. Reproduction as architecture

Keep fragment + seed-bank rails (A20/A33). Split plantlet vs stolon vs rhizome-division;
spore → hardscape; drop blanket `no_mutate` on clonal daughters (#362).
Library primary/secondary `repro_mode` by guild.

## 9. Ecology → form

Author `succession_stage` / `disturbance_affinity` on live genomes — **shipped I47**
(enrich guild derive + library reps; seed-bank bias live). One plasticity bridge
from zone maturity; defer gap-dynamics moonshots.

## 10. Procedural / shape migration

Procedural species = catalog-anchored jitter today (A29); correlation matrix (#374)
after schema. Absorb Spiral→Branch→Cattail onto habit path (A30); surface hosts stay.

## 11. Verification

- Wave A: architecture contract + wildform silhouette (#40)
- Per-habit smokes: rosette, fern lifecycle, stem engine, floater rafts
- Visual truth matrix per habit (A48); perf ceiling (A47)
- Physiology: dawn > night; pearls above surplus (A17)

## 12. Implement waves

```mermaid
flowchart LR
  A[Wave A schema] --> B[Wave B meristem]
  B --> C[Wave C plasticity]
  C --> D[Wave D repro]
  D --> E[Wave E truth]
```

**Top 15 (first swarm):** see [packets/50_plan_synthesis_outline.md](plant_accuracy_swarm/packets/50_plan_synthesis_outline.md)
— genome keys → habit dispatch → Cause B → phyllotaxis pins → rosette →
internode history → rhizome nodes → stolons → carpet → stem branching →
fern honesty → emersed packs → moss gate → repro rails → wildform smoke.

**Launch concurrency:** L1 Wave A → L2 parallel B01/B03/B04/B06/B09/B10 →
L3 dependents → L4 C → L5 D → L6 E.

## 13. Ready gate

- [x] ≥45/50 planning packets on disk (49/50; A45 light stub)
- [x] `IMPLEMENT_SWARM_PACKETS.md` ≤40 tickets with file→symbol, Effort, deps, smoke
- [x] Deduped against NATURALISM (extend IDs; no parallel backlog)
- [x] Wave A tickets acyclic (A01→A02→A03→A04→A06; A05∥A07)
- [x] Freeze checklist — remaining open slices named ([PA_E05_FREEZE_CHECKLIST.md](plant_accuracy_swarm/PA_E05_FREEZE_CHECKLIST.md): lily multi-lamina/#542, #645 pace, #46 dual foliage, A05-c lobes)
- [ ] Baseline smokes green after first implement PRs (gate for declaring “done”)

## 14. Packet index

| Range | Lane | Path |
|---|---|---|
| A01–A20 | Botanical accuracy | `plant_accuracy_swarm/packets/01`–`20` |
| A21–A35 | Engine audits / contracts | `21`–`35` |
| A36–A48 | Habit/engine plans + harness | `36`–`48` |
| A49–A50 | Ticket template + synthesis | `49`–`50` |
| Tickets | Implement swarm | [IMPLEMENT_SWARM_PACKETS.md](plant_accuracy_swarm/IMPLEMENT_SWARM_PACKETS.md) |
| Freeze | Remaining open slices | [PA_E05_FREEZE_CHECKLIST.md](plant_accuracy_swarm/PA_E05_FREEZE_CHECKLIST.md) |
| Hub | Status / queue | [plant_accuracy_swarm/README.md](plant_accuracy_swarm/README.md) |

---

*Implement swarm complete. New flora work extends director-doc IDs + the freeze checklist — not a fourth backlog.*
