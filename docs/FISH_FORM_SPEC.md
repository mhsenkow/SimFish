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

## Named aquarium varieties (December 2026)

The Library of Life **Species** tab now reads fish directly from
`TankConfig.SPECIES_LIBRARY`, alongside the existing plant catalog. Its quantity
control stocks 1–30 independent genomes, including pairs and schools. Freshwater
and saltwater labels describe the presets; they do not implement salinity or
compatibility enforcement. The older `real_species_fauna.gd` remains a coarse
phenotype-matching guide, not the source of playable stocking genomes.

`species_shelf.gd` adds bubble-eye and fantail goldfish, ocellaris clownfish and
yellow tang. Named marine species keep fixed presets; `reef_fish` remains the
optional mixed procedural reef population. Black balloon mollies retain a black
female coat; Oscars receive a longer dorsal base and larger head.

Three reusable anatomy fields are loaded, rendered, saved, inherited and included
in Library strain identity when expressed (legacy strain keys remain unchanged):

| Genome field | Default | Visible effect |
| --- | --- | --- |
| `eye_sac_size` | `0.0` (clamped 0–1.5) | Paired stepped translucent sacs below raised eyes |
| `dorsal_absent` | `false` | Suppresses dorsal rays, extensions and ornaments |
| `double_tail` | `false` | Two laterally separated caudal fans with upper/lower lobes |

Bubble-eye uses all three fields, consistent with the
[Goldfish Society breed guidelines](https://www.caoac.ca/post/the-goldfish-society-of-america-s-basic-breeds-guidelines).
Fantail keeps the dorsal fin and omits sacs. These are stylized procedural
interpretations, not scanned models. The raised eye line is an intentional fancy
variety exception to the default family eye-height bands.

Named shelf presets also set `hue_variation=0.01` (legacy default 0.07),
keeping individual differences within the species' color family. Clownfish use
`pattern_variation=0.0` (legacy default 1.0) to keep the bar layout stable.
Both parameters persist in offspring. Compressed body contour bands overlap the
flank and track segment width instead of floating above/below it.

Verification: `scripts/run_smokes.sh --include fish_varieties` checks selectable
genomes, built anatomy, inheritance, restoration and batch stocking. For clear
adult portraits, pass `FISH_PORTRAIT_CLEAR=1 FISH_PORTRAIT_TANK_ROW=0` to
`dev/fish_portrait.tscn` through `scripts/dev_run.sh`; the existing species list,
look and camera environment overrides still apply.

### Photo-referenced silhouettes and coats

`fish_reference_form.gd` supplies sampled cross-sections and continuous stepped
fin membranes for six named species. They use the existing voxel batcher,
animation pivots, pigment state, genome colors and save system. Other species
continue through the general procedural builder. Profile depth and length are
normalized against their preset so inherited proportion changes still apply.
Identity-colored cells retain markings at distance. Their pigments are converted
to linear instance color for rendering, with pigment composition in sRGB space.
The pixel look still quantizes these colors to the game's palette.

The following real photographs were visually inspected for anatomical cues;
photographs are references only and are not bundled or used as textures:

| Species | Reference | Implemented cues |
| --- | --- | --- |
| Bubble-eye goldfish | [Wikimedia photograph](https://commons.wikimedia.org/wiki/File:Goldfish_Bubble_Eye.jpg) | Egg-shaped back, no dorsal, paired pale rounded sacs below raised eyes, divided flowing tail |
| Black balloon molly | [Universal Images Group photograph](https://www.mediastorehouse.co.uk/uig/animals/black/black-balloon-molly-poecilia-sphenops-view-9485379.html) | Small pointed head, low rounded belly, dark coat, fanned dorsal; rounded-tail variety rather than the reference's lyretail |
| Oscar | [Aquarists Across Canada photograph](https://aquaristsacrosscanada.com/products/tiger-oscar-astronotus-ocellatus-2-5) | Robust oval, long rounded dorsal/anal outline, orange vermiculations on charcoal, tail ocellus |
| Neon tetra | [Aquarium Co-Op photographs](https://www.aquariumcoop.com/blogs/aquarium/neon-tetras-and-cardinal-tetras) | Slender silver body, blue lateral stripe, red restricted to the posterior lower flank, subdued forked fins |
| Ocellaris clownfish | [Absolutely Fish photograph](https://absolutelyfishnaturals.com/products/1-orange-ocellaris-clownfish) | Compact orange body, three dark-edged white bars with an irregular middle bar, rounded fins |
| Yellow tang | [Luc Viatour photograph](https://en.wikipedia.org/wiki/Yellow_tang) | Laterally thin disk, pointed snout, continuous tall dorsal/anal sails and pale caudal-peduncle scalpel |
| Fantail goldfish | Species shelf & breed guidelines | Egg-shaped orange body, upright dorsal sail, flowing divided double tail, paired pelvics |
| Gold balloon molly | Balloon molly silhouette family | Small pointed head, deep rounded golden belly, fanned dorsal, rounded tail |
| Angelfish | Classic scalare silhouette | Tall diamond compressed body, sweeping vertical dorsal/anal sails, trailing pelvic threads, zebra bars, lyre tail |
| Discus | Symphysodon silhouette | Near-circular laterally thin disc, continuous halo dorsal/anal fins, turquoise undulating striations, red iris |
| Betta / Halfmoon / Crowntail | Anabantoid show silhouettes | Upturned mouth, sweeping curtain anal fin, arched dorsal plume, trailing pelvics, veil / 180° halfmoon / notched crowntail fan |
| Pea puffer / Pufferfish | Globiform prey silhouette | Chubby pear-shaped body, high raised eyes, blunt beak, stubby squared paddle tail, leopard blotches on pale belly |
| Corydoras / Panda cory | Depressed armoured catfish | Arched dorsal hump, flat ventral belly, 3 pairs of sensory barbels, tall triangular dorsal, panda eye mask & peduncle saddle |
| Clown loach | Arched benthic loach | Arched orange-gold torpedo, flat belly, 3 pairs of barbels, three velvety black saddle wedges, bright red-orange forked tail |
| Flowerhorn | Hybrid cichlid silhouette | Prominent bulbous forehead nuchal hump (`kok`), crimson forebody, pearlescent spangles & dark flower line, pointed fin trailers |
| Swordtail | Livebearer silhouette | Slender upturned-mouth body, upright trapezoidal dorsal, elongated black-edged lower caudal sword |
| Pearl gourami | Lace anabantoid silhouette | Oval compressed body, pearl mosaic spangles, dark lateral line, warm orange breast, long filamentous ventral feelers |
| Rummy-nose tetra | Characin schooler silhouette | Slender silver torpedo, crimson-red nose/head, bold black-and-white horizontal checkered forked tail |

Development captures live under `output/fish_reference/` (ignored scratch
output). The final portrait includes male/female pairs and a smaller tank-distance
row; use `FISH_PORTRAIT_YAW` to inspect the three-dimensional form obliquely.
