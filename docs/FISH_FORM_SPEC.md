# Fish form spec — silhouette families (VISUAL_TRUTH #020)

One-page targets for **static side-profile anatomy** in `fish.gd` `_build_body`
([fish.gd:695–766](../shaders-godot/godot-project/scripts/fish.gd:695)) and
`TankConfig.SPECIES_LIBRARY` genomes. Distilled from hobby silhouettes and the
fish sections of [MOTION_REFERENCE.md](MOTION_REFERENCE.md) (steady
swimming, labriform discs, cory dash, pleco grazing, betta flare, puffer,
goby, hillstream, gar strike). **§07** items (e.g. 218 barbels, 248 eye
placement, 250 peduncle pinch, 256 angel height) cite **family rows** here —
do not invent one-off proportions per species.

**Citation rule.** A shelf species is on-spec when its adult genome fields and
built pivots fall inside the row's bands. Exceptions need a one-line note in the
PR; default is fix the species to the family row.

---

## How columns are measured (code anchors)

| Column | Genome / build field | Meaning |
|--------|----------------------|--------|
| **body_shape** | `body_shape` | Coarse `_build_body` branch: `fusiform`, `compressed`, `globiform`, `anguilliform`, `depressed`, `sagittiform`, `ribbon`. |
| **Eye height** | `eye_size_factor` + head pivot | Pupil centre on the head, **h** ∈ [0,1]: 0 = ventral lip, 1 = dorsal forehead (side view at gill). Default pivot `eye_y = 0.1·v·hp` → **h ≈ 0.50–0.55** on a typical head block ([fish.gd:3156–3161](../shaders-godot/godot-project/scripts/fish.gd:3156)). Fry/juv multiply `eye_size_factor` only; stage offsets belong in #236. |
| **Snout length** | `snout_length_factor`, `snout_pointed` | Extension beyond the cheek: **1.0** = stock template, **&lt;1** = blunt, **1.2–2.2** = long beak (clamped 0.5–2.5). `snout_pointed` adds the cichlid forward voxel ([fish.gd:748–749, 3266–3287](../shaders-godot/godot-project/scripts/fish.gd:748)). |
| **Body depth ratio** | `body_depth_factor` | Vertical stretch of body segments (typical shelf **0.6–1.8**; puffer/angel high, danio/pleco low) ([fish.gd:2048](../shaders-godot/godot-project/scripts/fish.gd:2048)). Pair with `body_shape` extras (`back_arch`, `ventral_profile`). |
| **Caudal peduncle width** | `_build_body` tail base | Lateral half-width of peduncle voxel / last body segment half-width. Base voxel **0.44·v** lateral, depth **0.38·v × `_peduncle_depth_scale()`** (`PEDUNCLE_DEPTH`, [fish.gd:3716–3721, 4261, 4281](../shaders-godot/godot-project/scripts/fish.gd:3716)). **Narrow** = visible pinch (#250); **wide** = tube-like (loach); **thick** = short waist vertically (globiform). |
| **Barbel count** | `barbel_count` / `has_barbels` | Whiskers under head; **−1** → 4 if `has_barbels` else 0 ([fish.gd:758–759, 2664–2668](../shaders-godot/godot-project/scripts/fish.gd:758)). Pairs = count ÷ 2. |
| **tail_shape default** | `tail_shape` | **0** forked · **1** fan · **2** lyre · **3** square paddle ([fish.gd:706–714, 3731–3737](../shaders-godot/godot-project/scripts/fish.gd:706)). |

**Locomotion** (not in the table) should match `body_shape` unless the genome
sets `locomotion_type` ([fish.gd:2740–2760](../shaders-godot/godot-project/scripts/fish.gd:2740)):
subcarangiform (torpedo schoolers), anguilliform (loach), labriform
(angel/gourami/depressed benthic), ostraciiform (puffer), thunniform (optional
cruisers).

---

## Per-family silhouette proportions

Shelf examples are representative keys from `SPECIES_LIBRARY`; assign every
species to exactly one row.

| Family | `body_shape` | Eye height **h** | Snout length | Body depth ratio | Caudal peduncle width | Barbel count | `tail_shape` | Shelf anchors | Motion reference |
|--------|--------------|------------------|--------------|------------------|-------------------------|--------------|--------------|---------------|------------------|
| Characin schooler | fusiform | 0.50–0.58 | 1.0, blunt | 0.75–0.95 | narrow (pinch) | 0 | **0** forked | `glassdart`, `rummy_nose`, `ember_tetra`, `neon_tetra` | Burst-and-coast |
| Cyprinid schooler | fusiform | 0.50–0.56 | 1.0 | 0.70–0.90 | narrow | 0 | **0** | `danio`, `rasbora`, `tiger_barb`, `scissortail` | Burst-and-coast |
| Livebearer | fusiform | 0.52–0.60 | 0.9–1.0 | 0.95–1.15 | narrow | 0 | **1** fan | `guppy`, `molly`, `platy`, `swordtail`, `endler` | Guppy sigmoid |
| Killifish / surface darter | fusiform | 0.58–0.66 | 1.0, upturned mouth | 0.80–0.95 | narrow–medium | 0 | **3** square | `killifish`, `hatchetfish` | Suction / surface strike |
| Anabantoid (betta, gourami) | compressed | 0.54–0.62 | 1.0–1.1 | 1.15–1.40 | medium | 0 | **2** lyre | `betta`, `gourami`, `paradise_fish` | Betta flare; labriform |
| Angelfish / deep disc | compressed | 0.50–0.58 | 1.0, `snout_pointed` | 1.50–1.85 | medium | 0 | **2** lyre | `angelfish`, `discus`, `severum`, `krib` | Labriform rowing |
| Fusiform cichlid | fusiform | 0.48–0.56 | 1.1–1.4 pointed | 1.00–1.30 | narrow | 0 | **0–1** | `ram`, `apisto`, `convict`, `oscar` | Suction feeding |
| Loach / kuhli | anguilliform | 0.44–0.52 | 1.0, downturned | 0.70–0.88 | wide (tube) | **8** (4 pairs) | **3** square | `mudsifter`, `clown_loach`, `yoyo_loach`, `kuhli` | Anguilliform wave |
| Corydoras | depressed | 0.46–0.54 | 0.9–1.0, downturned | 1.00–1.15, flat belly | medium (low profile) | **6** (3 pairs) | **3** square | `corydoras`, `pygmy_cory`, `panda_cory` | Cory air dash |
| Suckermouth catfish | depressed | 0.42–0.50 | 1.0–1.3 | 0.55–0.85 | wide | **4–6** | **0–3** | `pleco`, `bristlenose`, `oto`, `synodontis` | Pleco grazing |
| Hillstream / algae grazer | depressed | 0.44–0.52 | 1.0 | 0.55–0.75 | wide | 0–4 | **0** | `hillstream_loach`, `garra`, `siamese_algae_eater` | Hillstream glide |
| Puffer / globiform prey | globiform | 0.60–0.68 | 0.8–1.0 blunt | 1.40–1.70 | thick (short waist) | 0 | **3** square | `pufferfish`, `pea_puffer`, `figure_eight` | Puffer median-fin |
| Goby / small benthic | fusiform or depressed | 0.54–0.62 | 1.0 | 0.85–1.05 | medium | 0 | **0–1** | `bumblebee_goby`, `badis` | Goby hopping |
| Long-jaw predator | sagittiform | 0.50–0.58 | **1.4–2.2** pointed | 0.75–1.00 | narrow | 0 | **0** forked | `gar`, `needlefish`, `pike_livebearer` | Gar strike; S-start |
| Glass / ribbon cat | anguilliform | 0.50–0.56 | 1.0–1.2 | 0.65–0.80 | wide | 0–2 | **0** | `glass_cat`, `knifefish` | Anguilliform |
| Shark-profile cyprinid | fusiform | 0.48–0.55 | 1.0–1.1 | 0.90–1.15 | narrow | 0 | **0** | `red_tail_shark`, `rainbow_shark` | — |

---

## Defaults quick reference

| `tail_shape` | Silhouette | Typical families |
|--------------|------------|------------------|
| 0 | Deep fork | Tetras, danios, sharks, gar |
| 1 | Round fan | Guppies, mollies, goldfish-type |
| 2 | Long lyre | Betta, angelfish, endler swords |
| 3 | Square paddle | Cory, loach, killifish, puffer |

**Audit hooks:** `scripts/smoke_fish_form.gd` (VT #260) — per-species part
presence; `scripts/fish_portrait_roster.sh` + `scripts/smoke_species_identity.gd`
— silhouette separation (#259). When a row and a shelf genome disagree, **change
the genome** to match the row unless the row itself is wrong (then update this
doc in the same PR as the row fix).

*Last drafted for VISUAL_TRUTH_500 #020. Code pointers refreshed against
`fish.gd` body-skeleton block and `_build_body` peduncle/eye pivots.*