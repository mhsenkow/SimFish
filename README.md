# walstad loom

A generative pixel-art aquarium running as a 3D voxel scene through a palette-quantize + dither shader pipeline. Plants grow, fish school and breed, shrimp climb plants and snap at fry, snails crawl the glass and eat detritus, **clams filter waste from the column, corals respire + bleach + glow at night, dwarf gourami defend their territory and incubate fry in their throats**. The whole thing self-balances into a Walstad-style equilibrium over a few minutes of watching.

The aesthetic is **pixel art with sim depth underneath**. Internal sim runs continuous; render pass quantizes to chunky pixels + a 48-color palette with region-aware dither, hue-bank palette lock, optional outline + CRT overlay, and time-of-day tinting. Animation emerges from physics, not keyframes.

**Latest release: [v0.2.61](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.61)** · [GitHub Pages](https://mhsenkow.github.io/SimFish/docs/) · [Steam Early Access](https://store.steampowered.com/app/4796460/)

Docs map: [docs/INDEX.md](docs/INDEX.md) · release history: [CHANGELOG.md](CHANGELOG.md)

## Where things are at (December 2026)

| Area | Status |
|---|---|
| **Playable builds** | macOS (notarized), Windows, Linux, Android — free on [GitHub Releases](https://github.com/mhsenkow/SimFish/releases/tag/v0.2.61) · [App Store for iPhone, iPad and Mac](https://apps.apple.com/app/id6823230910) |
| **Steam** | Available in Early Access; desktop builds share the same game source as GitHub. |
| **Ecosystem sim** | Walstad nutrient loop, **46** scenario presets (`scenario_picker.gd`), **100** fish + **73** plant templates, saltwater reef mode, aquascaping craft |
| **Fish minds** | Active inference, world model, inter-fish signals, emotional contagion, and saved music associations |
| **Keeper loop** | On-device chat with the tank or a single fish, separate conversation histories and quick actions tied to replies |
| **Performance** | GPU bone-palette skinning for crowded fauna batches (~14× sync cut), instance-upload guards, school merges, adaptive fidelity; v0.2.56 hot-path + architecture hardening; v0.2.57 visual confirmation |
| **Motion** | Travelling-wave body bend, anticipation/follow-through, pose library, timing and exaggeration layers |
| **In progress** | Remaining Visual Truth open items (484/500), sentience eval harness hardening, mind-kernel GDExtension, Steam EA polish |

### Screenshots

Current captures from the game (**v0.2.57** / Visual Truth era habitats from v0.2.55; shelf and template picker chrome still from v0.2.38). Same quantize pipeline — water, light, and biotopes after the Visual Truth pass.

![Living planted aquarium with schooling fish, LED fixture and soft room lighting](docs/img/living-tank-v060.webp)

| | |
|---|---|
| ![Tank shelf with Living tank action](docs/img/tank-shelf-v038.webp) | ![Responsive template picker](docs/img/tank-templates-v038.webp) |
| Continue a tank or start a living garden | Browse 46 templates |
| ![Saltwater coral reef cube with marine fish and turquoise lighting](docs/img/reef-v055.webp) | ![Underwater photo-mode view with Snell window surface, driftwood and schooling fish](docs/img/close-fauna-v055.webp) |
| Reef cube · coral forms & marine fish | Photo mode · Snell's window & fauna |
| ![Wide Iwagumi stone garden with schooling fish](docs/img/iwagumi-v055.webp) | ![Tall blackwater biotope with layered substrate and warm lighting](docs/img/blackwater-v055.webp) |
| Iwagumi · wide stone garden | Blackwater · tall biotope |

![Clown Loach River with rocky banks and warm sand](docs/img/clown-loach-v061.webp)

![Golden-hour dusk room lighting over a planted tank](docs/img/dusk-room-v055.webp)

## Download

All builds live on the [Releases page](https://github.com/mhsenkow/SimFish/releases). Pick your platform:

### macOS — [`walstad-loom-mac.zip`](https://github.com/mhsenkow/SimFish/releases/latest/download/walstad-loom-mac.zip) (universal, Intel + Apple Silicon)

Unzip, then double-click `WalstadLoom.app`. Builds are **Developer ID signed and Apple-notarized** — no Terminal workaround needed.

### Windows — [`walstad-loom-windows.zip`](https://github.com/mhsenkow/SimFish/releases/latest/download/walstad-loom-windows.zip) (x86_64)

Unzip, then double-click `WalstadLoom.exe`. SmartScreen will warn that the publisher is unknown — click **More info** → **Run anyway**.

### Linux — [`walstad-loom-linux.tar.gz`](https://github.com/mhsenkow/SimFish/releases/latest/download/walstad-loom-linux.tar.gz) (x86_64)

```bash
tar -xzf walstad-loom-linux.tar.gz
./WalstadLoom-linux.x86_64
```

Tested on Ubuntu / Debian-based distros. The binary already has the exec bit set.

### Steam

Available in Early Access on [Steam](https://store.steampowered.com/app/4796460/). GitHub releases stay free; a Steam purchase helps fund more dev time.

## Pick your tank

Choose **+ Living tank** to start a populated Quick Garden with gentle lo-fi music and automatic feeding. Choose **Templates** to browse **46** curated themes, each combining a tank shape, substrate, aeration, lighting, and stocking. Every scenario produces a visibly different
silhouette of glass on the desk, not just a different fish mix.

| Scenario | Shape · W×D×H (units) | Highlights |
|---|---|---|
| **Beginner sandbox** | box · tuned starter | Safest learning tank — light stocking, established cycle |
| **Walstad Jungle** | box · 25×14×10 | Cardinal tetras and harlequins swim through stems above corydoras and shrimp |
| **Iwagumi Stone Garden** | wide box · 30×11×7.5 | Two schools above sunlit sand and a low carpet |
| **Blackwater Biotope** | column · 15×10×13.5 | Tall narrow tank, driftwood-stained warm water, killifish + cory + guppy |
| **Coral Reef Cube** | **cube** · 16²×10 | Saltwater · ocean sand · corals, anemones, clams, mixed reef morphs |
| **Cichlid Hex Showtank** | **hex** · 18²×12.5 | Hexagonal show tank, angelfish + gourami pairs defend wedges of floor |
| **Polyp Biosphere** | **sphere** · 16²×9.5 | NO fish — cherry shrimp colony, freshwater hydra polyps, filter-feeding clams |
| **Nature Aquarium Column** | **cylinder** · 17²×12.5 | Tall planted column, every behavior on display at once |
| **Apex Predator Den** | box · 23×14×9.5 | Cozy dim tank, betta + dwarf puffer contest opposite corners |
| **Shrimp sanctuary** | nano | Shrimp-focused colony, no fish predators |
| **Dutch competition** | planted | High-CO₂ red-plant showcase |
| **Nano reef** | small reef | Warmth / bleaching tutorial |
| **Crane Marsh** | shallow box · 17×8×5.6 | A porcelain crane and lotus lamp frame a school of chili rasboras |
| **Bronze Grotto** | nano box · 10×8×6 | Shrimp and snails graze around moss, cholla wood and a bronze snail sculpture |
| **Snail bar** | cleanup crew | Snail-forward stocking |
| **Valli jungle** | dense planted | Vallisneria-heavy reference jungle |
| **Hex jungle** | hex planted | Nonrectangular dense plant mass |
| **Counter nano** | countertop nano | Compact desk footprint |
| **Night lamp** | dim biotope | Night-forward lighting character |
| **Wildcard** | varies | Random or AI roll — preview before commit |

*(Dims above for the classic eight. Remaining themes live in
`scenario_picker.gd` `SCENARIOS` — **46** total.)*

Sizes are full width × depth × height in game units (Settings → Tank uses
the same numbers). All templates and catalogue vessels share one scale
(`scripts/tank_sizing.gd`, `TankSpec`: a 48 in tank is 20 units). Each
template records the size its stocking was tuned at (`stocking_ref_dims`);
schools and shrimp scale with volume^(2/3) and plant fill with floor area
from there, so a bigger tank is fuller, not emptier. Singles and pairs
(a betta, a predator pair) never multiply.
The picker's **Tank size** row (Compact 0.8x · Standard · Large 1.2x ·
Grand 1.4x) rescales the chosen template, and each card shows its size,
real gallons and the scaled resident count at that step.

The picker writes a config dict into `TankConfig` per scenario, so each tank
opens with the right `tank_shape`, `tank_half_w/d`, `tank_height`,
`substrate_type`, `aeration_type`, `light_warmth/energy/fixture`, and
`environment_preset` already set. Adding a new scenario is one Dictionary
entry in [`scenario_picker.gd`](shaders-godot/godot-project/scripts/scenario_picker.gd).

The **Guided setup** option remains available for building and stocking a tank yourself. Existing saved settings are preserved; the ready-to-watch defaults apply to fresh settings.

## What's in the tank

The tank is configured via a **stocking preset**. The scenario picker sets
one for you, but you can also pick directly from the Settings panel; it
sets the starting species mix, the phenotype spread, and (for the
reef preset) the substrate type. The included presets:

| Preset | What it produces |
|---|---|
| Classic community *(default)* | Cardinal tetras + harlequins + cory + dwarf gourami pair + cleaner shrimp |
| Community (balanced) | Tetras + guppies + bottom group + 1 betta apex |
| Tetra school (peaceful) | Pure schoolers + dense shrimp colony, no apex predator |
| Iwagumi (two schools) | Cardinal tetras and chili rasboras cross a wide stone garden |
| Apex predator + prey | Lots of prey + a betta and a puffer competing for snacks |
| Cichlid pairs | Angelfish + gourami pairs + cory (used by Cichlid Hex scenario) |
| Polyp lab (no fish) | Shrimp colony only — freshwater hydra polyps auto-spawn (sphere scenario) |
| Blackwater biotope | Killifish + cory + guppy + shrimp (used by Blackwater scenario) |
| Diverse founding stock | Every species, wide phenotype spread, evolution diverges fast |
| Single species (clones) | All glassdarts start identical; drift emerges slowly |
| Exotic mix (full reef) | All six new species, no glassdart/betta, angelfish centerpiece |
| Showcase tank | Every behavior on display: angelfish + gourami pairs + killifish + guppy + cory |
| Reef (saltwater) | Coral reef + mixed tropical school, each fish rolls a unique morph |
| Custom | Hand-set counts (UI exposes glassdart/mudsifter/shrimp counts) |

Species are defined in `tank_config.gd`'s `SPECIES_LIBRARY` — **100** playable
spawn templates (gated by `smoke_species_catalog_parity.gd`; core roster plus
`species_shelf.gd`). Named examples include cardinal tetra, mudsifter, betta,
killifish, guppy, Endler, rummy-nose, ember tetra, dwarf puffer, danio,
corydoras, angelfish, rasbora, otocinclus, bristlenose, dwarf gourami, mixed
reef morph school, hillstream loach, freshwater gar, goby, and severum.
`real_species_library.gd` / `real_species_fauna.gd` are read-only discovery
catalogs, not spawn tables. Adding a playable species is one Dictionary
entry; presets reference species by key and pick them up automatically.

Plus the cast that's not configurable per preset:
- **Plants** in four zones (background blades, midground rosettes, foreground carpet, moss clumps on driftwood) — voxel-by-voxel growth fed by the substrate nutrient field. Saltwater tanks replace plants with corals.
- **Shrimp** walking the substrate, climbing plants to nibble tips, snapping at the occasional baby fish or snail. Two color morphs (cherry-red and amber).
- **Snails** on the glass walls. Foot-pulse crawl, seek detritus, lay egg sacs that hatch into babies. Population-capped so the tank doesn't carpet.

Each creature is an **agent with a genome and a behavior tree**, ticking at 10 Hz with smooth render-rate motion. The food web is fully wired:

```
Plants ← substrate nutrients ← (waste settling + aquasoil reservoir leak + plant decay)
Shrimp ← detritus, plant tips, rare baby-snail/fry predation
Snails ← detritus (produce smaller pellets that settle)
Fish ← detritus, tall plants (≥12 biomass), rare baby-shrimp predation, specialist diets (snail-hunter, algae-grazer)
Substrate nutrients ← waste deposits + reservoir trickle
```

## Watch for

- Plants visibly growing taller every few seconds, with a soft warm rim at grazing angles (subsurface scattering, day-tracked so it fades at night)
- Fish schooling with cohesion + alignment + separation, view cones, and position prediction — the school anticipates turns instead of reacting to them
- **Per-species courtship** — the male's dance pattern matches the species' swim pattern: school/shoal → side-by-side parallel S-curve, dart → jerky lateral snap, hover → vertical figure-8 (angelfish), cruise → wide circling, meander → slow lateral display
- **Mouthbrooding** — after spawn, mouthbrooder females (angelfish, dwarf gourami) carry the brood visibly in their throats. A small bulge under the head grows for ~40 sim seconds before fry tumble out around her face
- **Territorial defense** — flagged species (betta, puffer, angelfish, dwarf gourami) defend a `home_radius` around their home point. Alpha rank = size_potential × age; bigger/older fish chases conspecific intruders away and nudges their stress up. Subordinates yield instead of fighting back
- **Cleaning symbiosis** — when a fish's stress rises, it swims to the nearest cleaner shrimp/wrasse, parks, tilts a flank toward the cleaner, and gets a stress drain while the shrimp gets a meal
- **Night sleep posture** — diurnal fish at deep night develop a small per-fish roll, hold near plant cover, and twitch awake every 8–25 seconds
- **Pre-stress gill flush** — rare head-pulse cough when stress is climbing (0.30–0.55) AND water quality is borderline (low O₂ or high waste). Visible early warning before actual panic
- **Pecking order at feed events** — ⌘+LMB on the water surface drops pellets. Bold fish (high dart_chance, low stress) see food from farther away and converge first; timid fish hang back at the rear of the queue
- **Spatial memory of feed taps** — the tank remembers your last 5 drop spots for 30 seconds. Hungry fish drift toward those locations even before pellets land, the way real fish learn habitual feeding stations
- **Stress contagion** — one startled fish broadcasts a flee impulse to nearby conspecifics. Tight-schoolers copy the heading exactly; loose-groupers flee directly away from the panic source. Panic rings ripple outward through the school
- **Coral polyp respiration** — each coral form pulses its growing-edge voxels (dome, branching, plate, feathery, brain, staghorn-fern). Anemone tentacles ribbon-wave with the current. Tips glow softly at night (bioluminescence)
- **Coral bleaching** — corals pale toward bone white when warmth crosses 0.78 or O₂ drops below 0.35. Polyp pulse collapses; recovery is slow when conditions return to safe
- **Clams** — bivalve shells open and close on a cycle. While open, a small siphon extends and pulls nearby waste particles in, depositing nutrients back to the substrate
- **Epiphytes** — moss and java fern attach to driftwood + rocks (not the substrate). They draw water-column micros instead of substrate nutrients
- **Trim-response branching** — when a fish grazes a stem voxel off a plant, the plant sprouts a side shoot from the cut node on the next growth tick (real apical-dominance loss → lateral bud activation)
- **Plants v2 realism** — night O₂ draw from dense planting; dawn pH/CO₂ swing; stem fragments drift and root; heterophylly at the waterline; aufwuchs on leaves grazed before tissue; seed bank germination; heritable plant genome drift across generations
- **Floaters v2 realism** — duckweed mats clump and part for surface fish; fry shelter under frogbit roots; full-coverage O₂ dip; azolla nitrate trickle; per-clump grazing replaces random dieback; eight morphs including water hyacinth and azolla
- **Distinct algae types** — surface scum at the air-water film, hair algae anchored to hardscape, green-spot dots on the glass walls, and the classic biofilm cluster all coexist instead of one global tint
- **Caustic-wave coupling** — caustic light spots on the substrate dance with the surface ripple field; disturbances visibly modulate the spotlight pattern
- **God-ray fish shadows** — when god rays are on, the 8 fish nearest the camera cast soft shafts of shadow through the beams
- **Glass meniscus** — a bright thin ring just above the waterline with a faint dark hairline below (faux refraction trick) curves the visible glass→water interface
- **Substrate sand ripples** — a low-frequency streak pattern on the top sand voxels walks forward over real-time sim-hours, suggesting current shaping the bed
- **Driftwood substrate-joint algae** — green moss/algae concentrates at the wood-meets-gravel band; cream biofilm dominates higher up
- **Day / night activity shift** — diurnal fish slow to a drift at night while bottom-dwellers (cory, mudsifter) pick up the pace, like real nocturnal loaches. Shrimp peak around dawn / dusk
- **Time-of-day palette** — same 48-color palette but the screen tint blends dawn → midday → dusk → midnight anchors continuously, breathing color across the day cycle
- **Death sequence** — old or starved fish tilt onto a flank, drift to the substrate, wither, and decompose into a mulm particle that fertilizes the substrate
- Population dynamics cycling — fry born, some eaten, survivors mature, breed, repeat

## Recent additions

Canon through **v0.2.61**: [CHANGELOG.md](CHANGELOG.md). Per-tag stubs:
`docs/RELEASE_v0.2.*.md`. Historical pass measurements:
[docs/archive/passes/](docs/archive/passes/). Full doc map:
[docs/INDEX.md](docs/INDEX.md).

### v0.2.61 — New ground

Forty of the 46 tank templates have a new look, and raised ground finally shows up: rocky banks in Clown Loach River, a temple on a mound in Sunken Ruins. Start a new tank from the template picker to see them. Your existing tanks keep their layouts.

[Release notes](docs/RELEASE_v0.2.61.md)

### v0.2.60 — Room to swim

The first view of Beginner Sandbox now takes in the whole aquarium, from the gravel bed to the lamp. Start a new tank to see the open swimming lane between two uneven banks of plants. Your existing tanks keep their layouts.

[Release notes](docs/RELEASE_v0.2.60.md)

### v0.2.59 — Fish that look around again

Fish eyes follow what they are looking at, gill covers open with each breath, and barbels and feelers trail behind a turn. Also fixes doubled snail shells and an Esc press that opened the quit dialog.

[Release notes](docs/RELEASE_v0.2.59.md) · [CHANGELOG](CHANGELOG.md#v0259--fish-that-look-around-again)

### v0.2.58 — Fish in their own colours

46 fish species that rendered as one flat colour now show their real bars, stripes, spots and fin colours. The glass and water are clearer, with less haze and glare.

[Release notes](docs/RELEASE_v0.2.58.md) · [CHANGELOG](CHANGELOG.md#v0258-fish-in-their-own-colours)

### v0.2.57 — Holistic visual confirmation

40-item world-class engineering pass: silent data-loss and shader fixes, leak/concurrency hardening, save/async races, hot-path allocation cuts, SimGate/AppServices/TankConfig/SpeciesCatalog architecture, CI boot/gdlint/`.glsl` gates, `vivarium_serve` security, schema/preview reconciliation.

[Release notes](docs/RELEASE_v0.2.57.md) · [CHANGELOG](CHANGELOG.md#v0257-holistic-visual-confirmation)

### v0.2.55 — Visual Truth pass

484 of 500 `VISUAL_TRUTH_500` items shipped: water and light, vessel and hardscape, fish and plant forms, camera and photo mode, UI chrome. Look sweep and footprint gate still open.

[Release notes](docs/RELEASE_v0.2.55.md) · [CHANGELOG](CHANGELOG.md#v0255-visual-truth-pass)

### v0.2.54 — species shelf, HUD, dance, performance

Expanded playable fish shelf and habitat presets; real template screenshots; start/HUD polish; swim↔music dance envelopes; crowded-tank performance.

[Release notes](docs/RELEASE_v0.2.54.md) · [CHANGELOG](CHANGELOG.md#v0254)

### v0.2.53 — smoke fixes, mind wiring, felt oxygen

- **Stability:** seven smoke regressions cleared; fish tails stay on the body; behaviour restored with lower fish/snail CPU.
- **Mind:** Mind panel reads through MindState; spark shaders, dawn latch, and felt oxygen land on live fish.

[Release notes](docs/RELEASE_v0.2.53.md) · [CHANGELOG](CHANGELOG.md#v0253)

### v0.2.52 — motion that reads as life, crowded tanks stay light

- **Travelling-wave bodies:** one stroke clock drives thrust and the visible tail; anticipation, follow-through, staging and exaggeration land from the creature-motion backlog.
- **GPU bone palette:** shared species batches skin on the GPU (~14× less per-frame fauna sync on the measured probe).
- **Store / Play:** refreshed Steam capsules; Android Play console notes and marketing assets.

[Release notes](docs/RELEASE_v0.2.52.md) · [CHANGELOG](CHANGELOG.md#v0252)

### v0.2.51 — a realism pass: real water, a lit room, a tank that has lived

- **Water as a fluid:** one solved current from airstones, filter and heater; plants, motes, bubbles, food and ripples move with it, and fish swim relative to it.
- **The tank lights its room:** dim room, bright surface, spill on the desk; the milky glass veil is gone. New **Tank glow** slider.
- **Depth:** haze by the water you look through; the surface mirrors the tank from below.
- **History in everything:** planted stands and crowned stem plants, spindle-shaped fish, branching driftwood with algae, gravel-over-soil at the glass, established snail colonies.
- **Reef on live rock:** arch, cave and bommie crusted in coralline, corals on the ledges, clearer water.

[Release notes](docs/RELEASE_v0.2.51.md) · [CHANGELOG](CHANGELOG.md#v0251)

### v0.2.50 — long-run ecology and cleaner first run

- **Ecology clock:** soil deposits survive terrain sync, algae follow the lamp, dead clumps return as litter, and births respect carrying capacity.
- **Long-run calm:** shrimp stop rebuilding the full tank mind each night tick; intro dialogs share one FIFO queue.
- **Silhouette polish:** stepped fish muzzles, darker pupils, denser fan-tail roots; shared foliage light include.
- **Includes v0.2.48 / v0.2.41:** labeled HUD, day clock, and the tank filling the desktop window.

[Release notes](docs/RELEASE_v0.2.50.md) · [CHANGELOG](CHANGELOG.md#v0250)

### v0.2.41 — the tank fills the desktop window

- **No black bars:** the view grows past the old 16:9 frame. A 16:10 screen shows more room above and below; a wider screen shows more to the sides.
- **Includes v0.2.40:** drawn nav icons on iPad and iPhone.

[Release notes](docs/RELEASE_v0.2.41.md) · [CHANGELOG](CHANGELOG.md#v0241)

### v0.2.40 — drawn nav icons

- **iPad and iPhone nav:** rail and touch buttons use 12×12 pixel icons instead of font glyphs that IBM Plex does not include and iPad does not substitute.
- **Same simulation:** color, habitats, and long-session work from v0.2.39 are unchanged.

[Release notes](docs/RELEASE_v0.2.40.md) · [CHANGELOG](CHANGELOG.md#v0240)

### v0.2.39 — color, habitats, and long-session performance

- **Color and light:** planted day/night LUTs match runtime banks; fish highlights keep pigment; bars share one continuous shaft curtain across four spots.
- **Living habitats:** foliage shelter, film-first grazing, handling pauses, snail rasping, and plant recovery without breaking growth/chemistry.
- **Crowded tanks and render:** spatial school merges, shared bone updates, single-instance uploads, bone-group culling, exact no-op guards.
- **Mind and tending:** owned worker handoffs, bounded recall, shared attention counts, complete starter habitats, appetite-based auto-feed.
- **Long sessions:** reusable fauna slots, departed-fish cache/job cleanup, weak material registries — keep living memories, drop stale work.
- **Validation:** 613 scripts, zero analyzer warnings; all 260 smokes pass (~156 s).

[Release notes](docs/RELEASE_v0.2.39.md) · [CHANGELOG](CHANGELOG.md#v0239) · [Pass archive](docs/archive/passes/) · [iOS App Store](docs/IOS_APP_STORE.md)

### v0.2.38 — quieter music, living defaults, and reliable ecology

- **Ready to watch:** one-click Living tank, populated Quick Garden, automatic feeding, softer lo-fi defaults, and clearer responsive menus and panels.
- **Softer sound:** quieter, filtered hats, gentler environmental and creature-event layers, and more coherent musical phrasing.
- **Individual motion and listening:** smoother turns, more varied swimming bouts, and bounded, saved associations between music, comfort, feeding and alarm. Sleep and stress consistently temper musical responses. These are simulated learning states, not a claim of consciousness.
- **Reliable reproduction and restores:** repair old seed script references, preserve coral forms and colors, respect plant capacity, recompute relocation height, and prevent seed or plant-chemical inventories accumulating on reload.
- **Stable highlights and shelf photos:** smoother fish sheen and bank lighting, bounded reflected highlights, automatic first-visit photos, atomic image saves, and correct UI visibility after taking a photo.
- **Less repeated work:** shared per-frame fish music responses, occupied-cell habitat queries, cached plant-chemical concentrations, and fewer temporary arrays in neighbour searches.
- **Validation:** 571 scripts compile with zero analyzer warnings; all 237 local smoke tests pass, with zero failures or timeouts. Targeted CPU benchmarks are recorded in the pass notes; they do not measure whole-game FPS.

[Release notes](docs/RELEASE_v0.2.38.md) · [CHANGELOG](CHANGELOG.md#v0238) · [Pass archive](docs/archive/passes/)

### v0.2.25 — polish & stability

- **macOS performance** — volumetric fog disabled on Metal (fence-timeout fix); shader-based light beams instead
- **Spawn safety** — fish spawn positions respect body radius; chemistry visuals flush immediately after load
- **Keeper UI** — feed dock status, time-pause stack for modal panels, governor-driven shader tier steps
- **Flow & atmosphere** — filter-jet flow lanes, foliage shimmer, improved room lighting sync

### v0.2.24 — mind kernel & soul spark

- **Mind kernel** — unified cognition tick, perf governor, GPU boids, batched fauna/waste particles
- **Soul / spark** — three-pass soul mind, fish spark behavior/expression, ΔG felt-self curves
- **Biome palettes** — eight water-type palettes with per-band shader globals
- **macOS** — Developer ID signed + notarized CI builds

### v0.2.23 — cognition stack

Active inference, GRU-lite world model, inter-fish signal bus, emotional contagion, sentience eval harness, keeper-care UI polish. See [CHANGELOG.md](CHANGELOG.md).

### Living balance pass (v0.1.66+)

A whole-system retune so every tank feels like a real, self-balancing,
forward-moving Walstad ecosystem (save format v4 → v5). Highlights:

- **Chemistry depth** — pH-driven toxic-ammonia (the same reading is benign at
  pH 6.6 and lethal at 8.5), KH buffering + GH/iron pools drawn down over a
  tank's life, substrate denitrification, aging aquasoil that depletes over
  sim-months, a biofilter that grows *and* dies back, and temperature/O₂-gated
  nitrification so a hypoxia event causes an ammonia rebound.
- **Circadian O₂** — a pre-dawn oxygen trough, warm-water O₂ ceiling, bloom-crash
  overnight sag, nitrite "brown-blood" gulping, and an optional smart-air solenoid.
- **Populations** — logistic breeding toward carrying capacity, Holling-II
  predator response + plant-cover prey refuge (predators can't wipe a school and
  starve in lean times), detritus-coupled shrimp/snail booms, staggered
  maturation, and genetic bottleneck scars on rescued lineages.
- **Trophic loop** — fry graze microfauna, corals feed at night, plant-health
  allelopathy vs algae, decomposer blooms on death, a grazer cascade, and random
  surface food pulses.
- **Plants** — CO₂ growth ceiling + Liebig's-minimum limiting factor, multi-week
  succession (fast stems early → slow rosettes/epiphytes), a young-tank diatom
  phase, grazer-specific algae control, and an iron pool that mutes reds when run down.
- **Long arc** — Day 30/60/90 maturation milestones, a stability curve, filter
  media that matures then clogs, anniversary reflections, and a persisted tank legacy.
- **Aliveness** — rest debt, mate loyalty, runts/size hierarchy, lifelong
  personality drift from frights, shoal-size social need, and weighted mourning
  for favorited individuals.
- **The metaphor** — gentle (never naggy) care nudges, an away-summary on return,
  and a quiet "the loop has closed" message once the tank truly self-sustains.

### Fauna intelligence (#16–24)
- **Mouthbrooding** — `is_mouthbrooder` genome flag; throat bulge mesh + delayed fry release event in `sim_driver.gd._release_brooded_fry`
- **Per-species courtship** — five distinct dance variants gated by `swim_pattern` inside `_tick_behavior`'s breed branch
- **Hierarchical territory defense** — alpha-vs-subordinate chase tier with stress-contagion to drive intruders out of `home_radius`
- **Cleaning symbiosis (fish side)** — stressed fish steer to nearest cleaner shrimp, slow, tilt, and gain stress drain
- **Sleep posture variation** — per-fish night-roll + occasional twitch (8–25s) for diurnal species
- **Pre-stress gill flush** — head-pivot pulse cough when water quality is borderline before stress hits the hide threshold
- **Pecking order at feed events** — `_boldness()` (dart_chance + low stress) scales food awareness range and pursuit cost
- **Spatial memory of feed taps** — sim-side 5-entry × 30 s ring buffer; fish drift toward remembered spots even before pellets land
- **Stress contagion** — extended startle propagation to all swim patterns; loose-groupers flee away, tight-schoolers copy heading

### Plant / coral precision (#25–32)
- **Coral polyp pulse** — per-tip voxel respiration on every coral form (dome, branching, plate, feathery, brain, staghorn-fern, anemone, sponge, hydra-fresh)
- **Anemone tentacle ribbon motion** — distinct two-axis undulation field, tips lifted past the base axis
- **Epiphytic plants** — `is_epiphyte` flag skips substrate consumption, uses water-column micros, anchors moss/java-fern to driftwood + rocks
- **Trim-response branching** — grazed nodes sprout side shoots on the next growth tick
- **Coral bleaching** — temperature/O₂ stress → pale-out + growth penalty; recovery is slow when conditions return
- **Distinct algae types** — `Algae.AlgaeKind` enum: cluster / surface-scum / hair / GSA-glass with niche-aware placement
- **Wider flower color variety** — 14 palettes weighted by light/warmth/saltwater/substrate + a 6% rare-bloom branch
- **Freshwater clams** — new `Clam` class: sessile bivalve filter feeders with shell hinge animation + siphon

### Retro 8-bit aesthetic (#1–7)
- Per-region dither strength (heavy on water/fog, light on saturated fauna)
- Time-of-day palette tint blending dawn → day → dusk → night anchors
- Integer-only nearest-neighbor upscale lock (optional)
- Toggleable 1-px edge outline shader
- 16-color hue-bank palette restriction
- Optional CRT scanline + vignette overlay
- Sprite-rounding camera (snaps eye position to render-pixel grid)

### Beauty & water fidelity (#8–15)
- Caustic intensity coupling to surface wave height
- Night bioluminescence (coral tips + `is_bioluminescent` fish lure)
- God-ray occlusion by 8 nearest fish silhouettes
- Plant subsurface scattering rim (day-gated)
- Filter intake bubble column (distinct from substrate gas escape)
- Glass meniscus ring with dark hairline below
- Substrate sand-ripple sculpting evolving over sim-hours
- Driftwood substrate-joint algae concentration

### Performance & responsiveness (#41–45)
- Plant spatial grid (cuts O(plants × fish) per-tick scans by ~5–10×)
- Distance LOD for fauna voxels via Godot's `visibility_range_end`
- Self-tuning render tier — rolling FPS average auto-steps resolution
- Frame budget tracks the actual fps cap, so a 30 fps-capped handheld no longer
  reads as permanently over budget (which used to pin every fish at the lowest
  cognition tier and max out shader cost)
- First-launch render resolution seeded from the detected device tier
- Crowded-fish pass: spatial school merges, stable school identities, shared bone
  transform updates, and one fin pose per rendered frame.
  [Measurements and remaining limits](docs/archive/passes/CROWDED_FISH_PERFORMANCE_20261008.md).
- Mind and tending pass: owned worker handoffs, bounded recall caches, shared
  attention counts, retained learning, complete starter habitats and appetite-based
  automatic feeding. [Measurements and validation](docs/archive/passes/TENDING_PERFORMANCE_20261009.md).
- Render/schooling follow-up: single instance uploads, bone-group culling bounds,
  exact no-op guards and cached neighbor selection, with behavior equivalence checks.
  [Measurements and remaining costs](docs/archive/passes/RENDER_SCHOOLING_PERFORMANCE_20261009.md).
- Long-session retention: reusable fauna slots, departed-fish cache/job cleanup,
  weak material registries and coarse plant-buffer maintenance preserve living
  memories while releasing stale work.
  [Aging probes and validation](docs/archive/passes/LONG_SESSION_RETENTION_20261009.md).
- Frame-budget sparkline in the Render panel
- Lazy substrate cell ticks (only diffuses dirty cells near active plants/waste)

### Mobile chrome
- Display safe-area insets (notch, punch-hole, home indicator) applied to the
  tank shelf, stats bar, footer, right rail and every side panel
- Touch targets sized from physical inches rather than render pixels, so a
  1536 px viewport stretched onto a phone still yields a ~7 mm button

### Tank scenarios (the picker shown above)
- **46** curated themes in `scenario_picker.gd` with distinct shapes (box, cube, hex, cylinder, sphere, …) + footprints + lighting + stocking
- Includes fishless (`polyp_lab`), reef / nano reef, jungles, night lamp, wildcard, and the classic Walstad / Iwagumi / blackwater set

## Controls

### Camera

| Input | Action |
|---|---|
| LMB drag | Orbit camera around the tank |
| Shift/Space + LMB drag, or middle-drag | Pan |
| RMB drag | Dolly (zoom by dragging) |
| Scroll wheel | Zoom in / out (toward cursor) |
| Trackpad two-finger vertical / horizontal | Zoom / yaw |
| Trackpad pinch | Zoom |
| Shift/Space + two-finger | Pan |
| W / S / A / D | Pan target on the horizontal plane |
| Q / E | Pan target down / up |
| Arrow keys | Orbit (yaw / pitch) |
| Alt + ← / → | Cycle follow target |
| F | Reset view |
| G | Toggle slow auto-orbit (cinematic) |
| Click on a creature | Open the PiP portal that follows it |
| C | Toggle PiP portal |
| ESC | Clear follow target |

### Talk to the tank

Press **Enter** to focus the chat box. Ask the tank “How is the water?” or
click a fish to follow it and ask “Who is your friend?” Press **Enter** again
or click **Send**. **Esc** clears your draft and **Stop** cancels a pending reply.

Open **Ask…** for questions about the current tank. Try “Who is hungry?”,
then “Tell me more.” After a change, ask “How about now?” or use **Changes?**.
The tank can also talk about its snails, shrimp, clams, and floating plants.
When the local model is already running, the tank can speak first during a
quiet moment. You can follow up on that observation for about 90 seconds.

Use **Residents** to find someone, or **Talk to tank** to return from a fish.
Each fish has a separate conversation. Unsent drafts stay with their intended
recipient while you're in the tank. The tank uses its last 16 ledger entries
to recall completed exchanges, including an introduction like “Call me Ash”
or a feeling like “I'm tired”. “Forget my name” stops nickname use. Previous
conversation text can still appear in the local history and Chronicle.

Gold questions fill the box so you can edit before sending. Teal buttons
open tools such as **Check water** or a group in **Residents**. **Pick flakes**
selects the food. Tap the water when you're ready to feed.

Direct replies require the local Guardian model on desktop. If it can't
answer, chat shows a status message. Ambient thoughts can still use templates.
Under **Settings → AI**, turn off **Quiet mode** and enable **Guardian voice
and local chat** and **Talk to the tank or a followed fish**. For individual
fish, enable **Fish thoughts when following or inspecting** too. If prompted,
choose **Enable local model** or **Download Guardian mind**.

### Simulation

| Input | Action |
|---|---|
| P | Pause / resume |
| 1 / 2 / 3 | Time-scale 1× / 4× / 16× |
| F12 | Photo (saved to user data dir) |
| T | Start / stop timelapse |
| B | Aquascape mode (place dirt / stone / driftwood, dig, drag logs) |
| O | Toggle Settings panel |
| R | Toggle Render panel |

### Top HUD

The top bar is responsive — desktop / iPad landscape get the full chip strip
with sublabels (state, fish, shrimp, snails, flora, water, morphs, alerts).
Medium widths drop the sublabels; phone-narrow widths fold the right-side
action cluster down to a bottom-right thumb zone. The HUD dims after a few
seconds of inactivity so it doesn't compete with the scene.

The Settings panel (`O`) lets you change tank dimensions, shape, lighting,
substrate, aeration fixture, and the stocking preset. Clicking **Apply**
saves the config and reloads the tank — if the substrate or preset changes
in a way the saved state can't survive (saltwater → freshwater, or a
different fish mix), the save is invalidated so the new stocking spawns
fresh.

### Multiple tanks

The main menu (back from any tank via the **≡ Menu** button) shows your
saved tanks as cards with thumbnails. Each tank has its own slot under
`user://tanks/<n>/` containing the per-tank config, save state, and a
last-rendered screenshot. Duplicate a tank to fork a configuration; delete
to free a slot.

## Build it yourself

Requires [Godot 4.6+](https://godotengine.org/download) (the project declares the `4.6` feature set).

For desktop Steam integration, install GodotSteam once:

```bash
./steam/install_godotsteam.sh
```

```bash
git clone https://github.com/mhsenkow/SimFish.git
cd SimFish
./scripts/godot.sh --path shaders-godot/godot-project tank_menu.tscn
```

Or open `shaders-godot/godot-project/project.godot` in the Godot editor and press F5 (main scene is `tank_menu.tscn`). The wrapper finds `/Applications/Godot.app` on macOS; set `GODOT_BIN` otherwise.

To export your own macOS build:

```bash
cd shaders-godot/godot-project
godot --path . --headless --export-debug "macOS" ../../build/WalstadLoom.app
```

### Test local chat on desktop

Install the native extension and bundled SmolLM2 model once, then run the
probe through the isolated launcher. It starts conversations with the tank
and a fish, checks real model replies and saves screenshots under
`output/dev_runs/`. It refuses to run with a mock model or the usual save directory.

```bash
./scripts/install_godot_llama.sh
./scripts/fetch_guardian_model.sh
GUARDIAN_LLM_HEADLESS=1 ./scripts/dev_run.sh --path shaders-godot/godot-project \
  --script res://dev/keeper_chat_probe.gd
```

Add `TANK_CHAT_SCENE=bronze_grotto` to the environment for a fishless tank,
or `TANK_CHAT_SCENE=crane_marsh` for named fish, promises, and oxygen recovery.
Combine the latter with `TANK_CHAT_PERSONAL=1` to exercise personal recall.
Use `--headless` before `--path` to skip screenshots.

### CI releases (macOS + Windows + Linux + Android)

Pushing a version tag builds all four platforms on GitHub Actions and uploads to [Releases](https://github.com/mhsenkow/SimFish/releases). macOS builds are Developer ID signed and notarized when `NOTARY_*` / `APPLE_ID` secrets are set.

```bash
git tag v0.2.54
git push origin v0.2.54
```

Workflow: `.github/workflows/release.yml` (Godot 4.6.3, export presets in `export_presets.cfg`). Run manually from **Actions → Release builds** for artifacts only (no Release unless tagged).

Steam desktop upload: `./steam/stage_content.sh` then `STEAM_USERNAME=you ./steam/upload.sh` — see [`steam/STEAMWORKS.md`](steam/STEAMWORKS.md).

## Repository layout

> Naming: the game is **walstad loom**. The GitHub repo is historically named
> **SimFish** (clone URLs below) and the local working copy is `iAquarium` —
> same project, three names.

```
SimFish/
├── shaders-godot/godot-project/    # THE GAME — open this in Godot
│   ├── tank_menu.tscn              # launch / picker scene (`project.godot` run/main_scene)
│   ├── main.tscn                   # in-tank scene: SubViewport (default 1024×576) + palette Display + TopHUD
│   ├── project.godot               # 11 autoloads (AppLog…GamepadInput); config/version tracks release
│   ├── scripts/                    # GDScript — see subsystem list below (~642 files, ~295 smokes)
│   ├── shaders/                    # .gdshader files (render pipeline below)
│   ├── assets/                     # theme + fonts
│   ├── dev/fixtures/saves/         # synthetic save fixtures (Holistic #011)
│   └── palettes/                   # 48-color planted + night palette PNGs
├── shaders-godot/
│   ├── make_palette.py             # generates palette PNGs from hex lists
│   └── README.md                   # rendering-pipeline deep dive
├── sim-rust/                       # reference Rust chemistry sim (nitrogen cycle) — NOT wired into the game
├── data-schemas/                   # JSON Schemas + examples for species/plant/substrate data
├── docs/                           # GitHub Pages + INDEX.md map, GOALS.md, idea backlogs, archive/passes/
├── steam/                          # Steamworks depots, upload scripts, store copy (store/STORE_PAGE.md)
├── style-guide/STYLE_GUIDE.md      # palettes, pixel rules, dithering
├── marketing/                      # capsule art, gameplay screenshots, logo lockups (sources/ = raw refs)
└── tools/render_preview.py         # standalone Python pixel-art preview generator (doc asset)
```

### `scripts/` by subsystem

- **Coordination / autoloads** — `sim_driver.gd` (10 Hz tick + save/load), `tank_config.gd`, `tank_saves.gd`, `save_manager.gd` / `save_helpers.gd` / `save_migrations.gd`, `species_library.gd`, `ai_director.gd`, `steam_service.gd` (+ `steam_service_desktop.gd`), plus `app_log`, `localization`, `guardian_llm`, `music_context`, `ui_ticker`, `gamepad_input`.
- **World build** — `world.gd`, `terrain_voxel_grid.gd`, `substrate_grid.gd`, `water_chemistry.gd`, `tank_footprint.gd`, `aquascape_controller.gd`, `aquarium_visuals.gd`.
- **Fauna** — `fish.gd`, `shrimp.gd`, `snail.gd` (+ `snail_egg.gd` / `snail_shell.gd`), `clam.gd`, `egg.gd`, `evolution_pressure.gd`, `fauna_voxel_builder.gd` / `fauna_boundary.gd`, `microfauna_swarm.gd`, and critter variants (`bristle_worm`, `sea_cucumber`, `trumpet_snail`, `wriggle_worm`, `tubifex_patch`, `mycelium_patch`, `biofilm_patch`).
- **Flora** — `plant.gd`, `branch_plant.gd`, `spiral_plant.gd`, `nautilus_plant.gd`, `fractal_moss.gd`, `cattail_plant.gd`, `lily_pad.gd`, `floating_plant.gd`, `coral.gd`, `algae.gd`, `leaf_shapes.gd`, `waste_particle.gd`.
- **UI / HUD** — `main.gd`, `hud_controller.gd`, `mobile_hud.gd`, `ui_panel_manager.gd`, `ui_icons.gd`, `panel_theme.gd`, `settings_panel.gd`, `render_panel.gd`, `sound_panel.gd`, `library_panel.gd`, `camera_views_panel.gd`, `fish_store.gd`, `scenario_picker.gd`, `creature_creator.gd` / `creature_naming.gd`, `lineage_tree_view.gd`, `walkthrough.gd`, `ollama_onboarding.gd`.
- **Rendering helpers** — `voxel_mat.gd`, `voxel_batch.gd`, `capture.gd` (F12 photo + timelapse).
- **Species data** — `real_species_library.gd` / `real_species_fauna.gd`.
- **Chrome geometry** — `safe_area.gd` (display cutout insets, viewport-space), `panel_theme.gd` (tokens, touch-target sizing, panel transitions).
- **Dev-only** — `motion_debug_overlay.gd`, `smoke_*.gd`, `dev/compile_check.gd`. Run smokes with `scripts/run_smokes.sh` (not `smoke_runner.gd`).

### `shaders/` (the pipeline)

`palette_quantize.gdshader` is the output stage (48-color LUT + Bayer dither + region dither + outline + CRT). `voxel*.gdshader` family are the faceted unshaded voxel materials (+ `voxel_mm`, `voxel_translucent`). `foliage*.gdshader` adds plant sway + SSS rim for both leaves and batched stems. Water/glass stack: `water.gdshader`, `glass.gdshader`, `caustics.gdshader`, `substrate_caustic.gdshader`, `substrate_opaque.gdshader`, `surface_ripple.gdshader`, `bubble.gdshader`, `god_ray.gdshader`. `circle_mask.gdshader` masks the PiP portal; `palette_tint.gdshaderinc` is the shared tint include.

## Architecture notes

**Rendering pipeline.** The 3D voxel scene lives in a `SubViewport` whose
default internal size is **1024×576** (`TankConfig.render_width/height`;
adaptive quality and potato tiers may step this). A full-window `TextureRect`
displays that buffer through `palette_quantize.gdshader`, which snaps every
output pixel to one of 48 palette colors using Bayer 4×4 dither between the two
nearest hits, then nearest-neighbor upscales. Voxel materials use
`voxel.gdshader` — unshaded, face-based brightness (top 100%, sides 82% / 68%,
bottom 50%) so cubes self-light without a directional light fighting the
palette. Light energy in the environment is at 0.3 for soft fill only.
(Style-guide historical `384×216` target remains design intent for a future
locked tier — runtime default is the TankConfig pair above.)

**Simulation pipeline.** Behavior decisions and ecology run at 10 Hz in
`SimDriver._tick()`. Mind ticks nest inside `Fish.tick`. Motion integrates at
render rate in each creature's `_process()` — fish and shrimp use a
**heading + speed** model with bounded turn rate and linear acceleration so they
curve through arcs instead of teleporting. Banking on yaw rate gives them a
visible roll into turns. Authoritative clock/state/RNG ownership:
[`ARCHITECTURE.md`](ARCHITECTURE.md) (Holistic #010). God-object carve /
module map: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).

**Schooling.** Boids with three upgrades: view cone (~115° in front), position prediction (cohesion targets `neighbor.position + neighbor.velocity * 0.4`), and speed matching toward school average.

**Food web.** Waste particles are produced by every eat event and decay. Each "eat waste" event produces a smaller leftover at the eater's position (40% of original value) — energy cascades down through the trophic levels until it falls below 0.04 and is lost. The substrate grid has a slow reservoir leak representing aquasoil bedrock; without it the nutrient pool would bleed out as waste gets snapped up before settling.

**Lifecycles.** All fish + shrimp move through fry → juvenile → adult → senescent → dead. Senescent fish visibly fade their voxel colors. Adult pairs court (fish 6s, shrimp 4s) before spawning. Fish lay visible egg clusters that incubate ~30s before hatching. Shrimp spawn fry directly. Natural deaths (old age, starvation) play a 3.5s sink + tilt + wither animation before queue_free; predator kills are still instant so eaten-vs-died-of-old-age reads distinctly.

**HUD.** The top bar is a single `TopHUD` Control with three child panels: left cluster (Menu / Render toggle), center StatsBar (BBCode-tinted chip strip), right cluster (Portal / Aquascape / Buy / Settings toggles). A responsive layout function (`_apply_hud_layout`) detects viewport width + touch and switches between wide / medium / compact presentations — compact moves the right cluster to the bottom-right thumb zone. The HUD auto-dims to ~45% modulate after 6 seconds of no input.

**Panels.** `panel_theme.gd` is a static helper class that provides shared chrome, typography, form rows, and primary/secondary buttons for the Settings, Render, and Fish Store panels. One palette token change cascades across every panel — no per-panel restyle.

**Motion stability.** Fish run their physics in sub-steps of ≤0.05s so high time-scale (4×, 16×) doesn't overshoot the steering target and produce the "spinning in place" bug. Shrimp use a simpler 0.04s dt cap. Both have a heading-finite NaN guard and skip `look_at` when speed is below 0.04 (to stop micro-orientation snaps when nearly stationary).

**Persistence.** Each tank slot has its own directory under `user://tanks/<slot>/` with `config.cfg` (tank parameters), `state.json` (full sim snapshot — substrate, plants, fish, shrimp, snails, eggs, waste), `meta.cfg` (name, runtime, timestamps), and `thumbnail.png`. The save header includes `substrate_type` and `tank_preset` so `TankSaves.is_active_save_compatible()` can reject loads that would put saltwater fish in a freshwater tank or load the old preset's stocking after the player switched presets.

**Save recovery.** If the game cannot read a snapshot, choose **Restore from backup** to load the newest compatible copy from `state.json.bak`, `.bak.1`, or `.bak.2`. The option appears only when a usable copy exists. **Back to tanks** leaves the files untouched. **Start fresh** moves the snapshot and its backups into the slot’s `invalidated/` directory. A save from a newer game version stays in place until you open it with a compatible build.

## Roadmap

Done since the original roadmap:

- [x] Save/load tank state — per-slot state.json with substrate + preset compatibility checks
- [x] Multi-tank menu — duplicate, delete, switch between tanks
- [x] More fish species — **100** playable `SPECIES_LIBRARY` templates + mixed-morph reef school
- [x] Multiple biotopes — the Reef preset switches the world to saltwater + corals
- [x] Mobile support — touch input, bottom-right action cluster, idle-dim HUD
- [x] Day / night behavior shifts — diurnal vs nocturnal activity multipliers
- [x] Death sequence — sink + tilt + wither + mulm drop, instead of instant pop
- [x] Mouthbrooding + per-species courtship + territorial defense + cleaning symbiosis (fauna intelligence batch)
- [x] Coral polyp pulse, anemone ribbon motion, bleaching, distinct algae types, epiphytes, trim-response, flower variety, clams (plant/coral precision batch)
- [x] Region-aware dither, time-of-day palette, integer upscale, outline shader, palette bank lock, CRT overlay, pixel-snap camera (8-bit aesthetic batch)
- [x] Wave-coupled caustics, night bioluminescence, god-ray fish occlusion, plant SSS, filter bubble stream, glass meniscus ring, sand ripple sculpting, driftwood algae (beauty + water fidelity batch)
- [x] Plant spatial grid, voxel LOD, self-tuning render tier, frame-budget sparkline, lazy substrate ticks (performance batch)
- [x] New-tank scenario picker — **46** themed combos with distinct shapes + footprints + stocking (`scenario_picker.gd`)

Up next: [`docs/GOALS.md`](docs/GOALS.md) (sections A–H checklist) and the
director backlogs in [`docs/INDEX.md`](docs/INDEX.md) (Holistic 400, mega
campaigns, motion toolkit). Remaining work clusters around the background-object mode (transparent
window, click-through, multi-monitor), **multi-tank wallpaper (#50)**,
more generative variety (markings, pattern types, asymmetry), and per-tier
mobile polish.

## License

**[MIT](LICENSE)** — © 2026 Matthew Senkow. Use, fork, and ship derivatives freely; keep the copyright notice (that is the citation). Selling on Steam / GitHub Releases stays fine under MIT.

Third-party: IBM Plex fonts under SIL OFL 1.1 (`docs/fonts/OFL.txt`, `shaders-godot/godot-project/assets/fonts/OFL.txt`). `sim-rust/` is separately `MIT OR Apache-2.0` in its `Cargo.toml`.
