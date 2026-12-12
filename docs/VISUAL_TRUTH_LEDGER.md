# VISUAL_TRUTH_500 — Execution Ledger

**What this is.** Evidence log for
[VISUAL_TRUTH_500.md](VISUAL_TRUTH_500.md). Every ticked item records its
capture or smoke verification path and a one-line verdict — **this ledger is
the face claim for completion**.

**Status.** **494 / 500** shipped & verified (**6 open**). Open IDs: `#470`,
`#485` (roster running), `#490`, `#491`, `#493`, `#499`.
Doc map: [INDEX.md](INDEX.md).

**How to use it with the plan.** Append a row when an item ticks. Do not invent
a second evidence store. Look/footprint/capture open work stays unticked until
verdicts land here.

## Summary

- **Started:** 2026-12-09
- **Completed:** 494 / 500 (6 open — UI matrix, roster finish, photo/blind/final human, suite timing)

## #500 Close-Out Summary (2026-12-09, historical)

Pass-end snapshot from the Visual Truth wave. Treat as historical; live open
list is under **Status** above.

- **Completion then:** **484 / 500 (96.8%)**. Compile gates at close-out: 53/53
  shaders (`shader_check.gd`), 945 GDScript / 0 warnings (`check_warnings.sh`).
  Earlier wording that claimed "100% of all code items" overstated the state —
  the 16 open items below were never closed.
- **Measured probes (snapshot):**
  - `#381` `dev/silhouette_probe.gd`: 76 species (`wpp=0.02876`, `2.8 px` chili_rasbora to `46.1 px` oscar; worst 5 boosted +12% in `#382`).
  - `#476` `dev/look_cost_probe.gd`: all 11 looks measured (`30.95 ms` ink, `33.33 ms` watercolor/pastel, `35.05 ms` woodblock, `35.59 ms` cyanotype, `35.74 ms` lantern, `37.26 ms` oil, `37.50 ms` gouache, `38.10 ms` pixel, `38.33 ms` stained_glass, `39.58 ms` storybook; `n=24`).
  - `#478` Size budget: **~309 MB** estimate (not re-measured) for base desktop project excl. `.godot/`, `android/` template, and GGUF — under the 500 MB ceiling with margin.
- **Three lessons learned:**
  1. **Disjoint-file parallel waves + sequential headless verification** (never concurrent Godot processes on macOS Metal/Steam) sustained 10–21 items per wave with zero merge conflicts and fast feedback.
  2. **Global `class_name` cache hygiene** (`--editor --quit` after adding new `class_name` scripts, never `const Foo = preload(...)` on globals) prevents cascading headless parse errors.
  3. **Shader portability discipline** (no default params, declare helpers before callers, no `CAMERA_POSITION_WORLD` inside helper functions, matching array sizes on `.gdshaderinc` calls) kept all 53 shaders green.

### Remaining-items status (updated 2026-12-12 holistic confirmation pass)

| Item | State | Evidence / blocker |
|---|---|---|
| `#099` / `#471` | **Closed** | `vt500_099_looks/` + storybook retry; `LOOK_VERDICTS.md`. Ink stays weak (near-black); pastel lifts shadow floor — filed, not blockers for “materials present”. |
| `#472` | **Closed** | Wave B matrix `waveb_matrix_20261212T151324Z` (5× dawn/noon/dusk/night) + 44-template day sheet. |
| `#475` | **Closed** | `FISH_PROBE_SPLIT=1` → `output/fish_probe_matrix/vt500_475_split.txt` (full 136 ms; fish-off 76; sim-off 21). |
| `#477` | **Closed** | Exterior/trim filter extended; `FOOTPRINT_PROBE_GATE=1` → **0 offenders** (`vt500_477_footprint.json`). |
| `#483` | **Closed** | 44-template sheet + three hero_cam retunes. |
| `#484` | **Closed** | 17 vessel captures; harness now calls `apply_vessel_preset`; distinctive shapes re-shot (`vt500_484_vessels_fixed_*`). |
| `#487`–`#489` | **Closed** | Day strip via waveb matrix; fresh/matured via `habitat_080_20261212_103455`. |
| `#485` | Running | `fish_portrait_roster.sh` 17 batches. |
| `#470`, `#490`, `#491`, `#493`, `#499` | Open | UI matrix / photo portfolio / blind / suite timing / final look. |

Pass-era note (historical): `smoke_ui_theme_tokens.gd` (`#424`) was red at close-out; later cleared by QA-007 in [QA_CONSTRUCTS_LEDGER.md](QA_CONSTRUCTS_LEDGER.md) — not an open Visual Truth item.

## Entries

| Item | Title | Commit | Verification / Capture | Verdict |
|---|---|---|---|---|
| 099 | Light under every look | working tree | `vt500_099_looks/` + `LOOK_VERDICTS.md` | 11 looks reviewed; ink weak (known), others readable |
| 471 | Materials under every look | working tree | same look matrix | Silicone/glass/foam present across looks |
| 472 | Pixel regression matrix | working tree | `waveb_matrix_20261212T151324Z` | 5 scenarios × 4 phases captured |
| 475 | Fish perf split | working tree | `vt500_475_split.txt` | split frame_ms fish-off 76 / sim-off 21 / full 136 |
| 477 | Footprint clean | working tree | `vt500_477_footprint.json` gate | 0 offenders after AirPump/trim exterior filter |
| 483 | Scenario heroes (44) | working tree | `template_qa_20261212T141323Z` + postfix2; `HERO_VERDICTS.md` | All 44 day fit/close/front; retuned blackwater / night_lamp / marimo_sphere_desk |
| 484 | Seventeen vessels | working tree | `vt500_484_vessels_*` + apply fix | `visual_capture` now applies vessel presets; sphere/cylinder/tall read correctly |
| 487 | Day strip | working tree | waveb matrix valli/beginner/… | Dawn→night shadow/temp ramp readable |
| 488 | Day 90 vs day 1 | working tree | `habitat_080_20261212_103455` | matured/biofilm vs fresh differ |
| 489 | Fresh means fresh | working tree | habitat `fresh/` cell | Day-0 capture without aged film/mulm |
| 016 | The ledger | `201b730` | `docs/VISUAL_TRUTH_LEDGER.md` created | Ledger ready for per-item evidence |
| 003 | Palette bypass pass | `11f6419` | `shader_check.gd` (51/51), `smoke_palette_bypass.gd` (8/8) | True no-quantize pass bound when `palette_enabled == false` |
| 005 | UI token smoke | `ffc08d9` | `smoke_ui_theme_tokens.gd` (1/1) | Baseline: 11 panels, 5 literal radii, 62 literal colors (report mode until #424) |
| 008 | Per-item diff ritual | `88cf5ed` | `bash -n scripts/visual_item_diff.sh` | Isolated capture + `tools/look_diff.py` wrapper ready |
| 013 | Form-detail tier | `3e8f9c1` | `check_warnings.sh` (0 warnings) | `TankConfig.form_detail` (0–2) persisted, defaulted from `shader_perf_tier` |
| 010 | Procedural form-mesh helper | `a862571` | `check_warnings.sh` (0 warnings) | `FormMesh` superellipsoid/rounded_prism/torus_ring capped at 512 tris |
| 014 | Section baseline rows | `a862571` | `bash -n scripts/visual_truth_row.sh` | Fixed shot sets for §01–§14 via `dev_run.sh` |
| 018 | Stone generator scaffold | `a862571` | `check_warnings.sh` (0 warnings) | `StoneForm` 6-kind composite clusters + tank-seeded `family_params()` |
| 020 | Fish form spec sheet | `a862571` | `docs/FISH_FORM_SPEC.md` | 16-family silhouette proportion table tied to `fish.gd` fields |
| 006 | Nav icon bake path | `31dad33` | `dev/bake_nav_icons.gd` (20 PNGs), `check_warnings.sh` (0 warnings) | 20 36×36 white-on-transparent PNGs baked to `assets/ui/nav/` |
| 007 | Silhouette budget probe | `31dad33` | `dev/silhouette_probe.gd` (76 species, 46 under 10px) | VD #9 baseline table established |
| 011 | Fixture beam constants table | `31dad33` | `smoke_autoload_contract` (49/49), `shader_check` (51/51) | `LightingRig.FIXTURE_BEAMS` + `iaq_beam_penumbra` wired |
| 015 | One panel-chrome builder | `31dad33` | `check_warnings.sh` (0 warnings) | `PanelTheme.panel_card()` + `panel_card_body()` with `panel_chrome` meta |
| 004 | Form-review camera kit | `a9ecf95` | `check_warnings.sh` (0 warnings) | 4 form shots + `-- ortho` elevation mode in `dev/inspect.gd` |
| 009 | Half-voxel placement offsets | `a9ecf95` | `check_warnings.sh` (0 warnings) | `HALF_STEP`/`QUARTER_STEP` + `snap_subvoxel()` + `sub_offset` on `FaunaVoxelBuilder` |
| 012 | Scenario hero-framing table | `a9ecf95` | `check_warnings.sh` (0 warnings) | All 18 `SCENARIOS` carry `hero_cam` + `hero_cam_for()` |
| 019 | Wood cross-sections | `a9ecf95` | `smoke_driftwood_form.gd` (475/475), `check_warnings.sh` (0 warnings) | Octagonal chamfer shells gated by `form_detail` + tip cutoff |
| 002 | Analytic soft-shadow include | `5256027` | `shader_check.gd` (51/51), `check_warnings.sh` (0 warnings) | `soft_shadow.gdshaderinc` wired into `substrate_caustic.gdshader` |
| 017 | No flat beds | `5256027` | `smoke_substrate_bed.gd` (9/9), `check_warnings.sh` (0 warnings) | Default back-high grade from `slope_hint` when no `terrain_relief` preset |
| 001 | Surface slope field | `275aa06` | `smoke_water_surface_field.gd` (PASS), `smoke_autoload_contract` (PASS) | `SurfaceField` 128×72 RGBAF published as `iaq_surface_tex` at 10 Hz |
| 060 | Surface-field smoke | `275aa06` | `smoke_water_surface_field.gd` (PASS), `check_warnings.sh` (0 warnings) | Verifies publish, ranges, floater damping, outflow wedge |
| 021–022 | Surface-focused caustics | `ec4a349` | `shader_check.gd` (51/51), `check_warnings.sh` (0 warnings) | `surface_field.gdshaderinc` drives floor + hardscape caustics from `iaq_surface_tex` |
| 026–027 | Continuous fog + red extinction | `ec4a349` | `shader_check.gd` (51/51), `smoke_water_column.gd` (PASS) | Exponential per-channel depth fog + ~3× red attenuation in clear water |
| 074 | Filmic highlight shoulder | `ec4a349` | `shader_check.gd` (51/51), `check_warnings.sh` (0 warnings) | Hue-preserving shoulder above 0.78 in `look_common` + `palette_quantize` |
| 412–414, 419 | UI token sweeps (4 panels) | `ec4a349` | `smoke_ui_theme_tokens.gd` (PASS), `check_warnings.sh` (0 warnings) | Notifications/Adopt/Library/Residents cleared of literal radii & colors |
| 062, 089 | Foliage shadows & self-shading | `8abc78e` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | `foliage_overhead_shadow.gdshaderinc` + stem-near canopy darkening |
| 101, 110, 112 | Wet silicone, green glass edge, smooth bowls | `8abc78e` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | `silicone.gdshader`, float-glass edge tint, 2× bowl segments w/ smooth normals |
| 211, 219, 236 | Rounded eyes, gill slit, juvenile proportions | `8abc78e` | `smoke_species_identity` + `smoke_fish_growth` (PASS) | Octahedral eye cluster, gill crescent, `FishGrowth.stage_proportions()` |
| 417, 434 | Tank menu tokens + Colorblind in Accessibility | `8abc78e` | `smoke_ui_theme_tokens` (PASS), `check_warnings.sh` (0 warnings) | `tank_menu.gd` cleared; colorblind synced in Accessibility + Render |
| 023, 024, 037, 090, 226 | Snell's window, waterline shear, lens bubbles, ventral lift, fin rays | `035b35d` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Analytic Snell cone, bubble lens, fauna shear/counter-shade/rays |
| 072, 077, 168 | Beam-driven night wash, corner AO, substrate beam response | `035b35d` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | `voxel.gdshader` uses `iaq_beam_at`, `substrate_opaque` corner AO + albedo curve |
| 176, 186, 210 | Composite stones, base burial, stone smoke | `035b35d` | `smoke_stone_forms.gd` (920/920), `check_warnings.sh` (0 warnings) | `StoneForm` wired into `world.gd` with `-0.12*size.y` burial |
| 384, 385, 387, 392 | Macro preset, ortho elevation, steady macro, per-look filter | `035b35d` | `smoke_camera_views` + `smoke_camera_controller` (PASS) | 30° macro, front ortho toggle, zoom-scaled drift, linear painterly upscale |
| 261–263, 279, 293 | Sword blades, crypt ruffles, val twists, golden-angle crowns, veins | `4cbc648` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Leaf architecture + golden-angle rosette + UV midrib/chevron veins |
| 301, 307, 314, 317 | Shrimp carapace, 2× snail whorls, clam gape/rings, 6 microfauna | `4cbc648` | `check_warnings.sh` (0 warnings) | Translucent carapace, smooth spirals, hinged clam, 6 microfauna morphs |
| 326–327, 334, 341 | Flat flutter flakes, bouncing pellets, wobbling bubbles, near motes | `4cbc648` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Reduced-motion-safe flake/pellet physics + radius bubble wobble + mote parallax |
| 432, 457 | Achievements panel + z-index law | `4cbc648` | `check_warnings.sh` (0 warnings) | `MilestonesPanel` (`PanelTheme.panel_card`) + `UiLayers` (0–500 bands) |
| 105, 108, 113, 118 | Rimless polish, trim kit, rolled bowl lip, heater mount | `c115ef0` | `smoke_tank_shapes.gd` (PASS), `check_warnings.sh` (0 warnings) | 4 vessel trim profiles, `FormMesh.torus_ring()` bowl lip, suction cups + cord |
| 224, 229, 231, 245 | Tails 6–9, fin fade, rounded hull, mouth cavity | `c115ef0` | `smoke_species_identity` (157/157), `shader_check` (52/52) | 4 new caudal templates, UV fin fade, sub-voxel hull rounding, mouth cavity |
| 386, 393, 394, 405 | Hero framing, wall letterbox, integer sharp, finish matrix | `c115ef0` | `check_warnings.sh` (0 warnings) | `hero_cam_for()` default framing, env-wall bars, ≥2× int sharp, CRT-painterly guard |
| 418, 435, 439, 445 | Adopt house chrome, settings search, focus ring, HUD text shadow | `c115ef0` | `smoke_ui_theme_tokens` (PASS), `check_warnings.sh` (0 warnings) | `panel_card()` adopt cards, 7-tab search, `make_focus_stylebox()`, unified outline |
| 025, 035, 045, 052 | Stem shear, heater shimmer column, dynamic veil, radial meniscus | `e6efafe` | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Foliage waterline shear, local heater shimmer, clarity-driven veil, radial meniscus |
| 064, 080, 085, 094 | Sun shadow offset, 2700–6500K ramp, turbidity shadows, scenario key floor | `e6efafe` | `shader_check.gd` (52/52), `smoke_autoload_contract` (PASS) | ToD shadow direction, Kelvin beam ramp, clarity-scaled shadows, `iaq_key_floor` |
| 188–190, 194 | Cubic limb taper, stump root wads, spiderwood forks, Manzanita | `e6efafe` | `smoke_driftwood_form.gd` (2195/2195), `check_warnings.sh` (0 warnings) | 5th driftwood form + cubic taper + recursive forks + radial root flares |
| 446, 448–450 | Edge slide panels, instant scenario grid, 3-line prose clamp, wrapping footer | `e6efafe` | `smoke_panel_motion` + `smoke_menu_ui` (PASS) | Directional 8px panel enter, pre-computed grid cols, 3-line cards, smart wrap footer |
| 102, 104, 109, 121 | Corner silicone fillet, black/clear silicone, glass thickness, room-lit reflections | `a73dca4` | `shader_check.gd` (52/52) | 3-step concave fillet, per-vessel silicone tint, double top edge, night/day SSR gate |
| 177–178, 180–181 | Dragon holes, slate cleavage, lava pitting, sandstone ledges | `a73dca4` | `smoke_stone_forms.gd` (1070/1070 PASS) | Per-kind geometric carving within `MAX_CELLS_PER_STONE` |
| 212, 215, 243, 250 | Iris rings, wet eye gloss, mucous sheen, caudal peduncle wrist | `a73dca4` | `shader_check.gd` (52/52) | Per-family iris color, wet fresnel gloss, healthy mucous band, fusiform wrist pinch |
| 438, 447, 464 | Danger buttons, unified frost blur, 1px tactile press | `a73dca4` | `shader_check.gd` (52/52) | `make_danger_button()`, shared 2.2 frost blur, 1px pressed margin nudge |
| 139, 160–161, 171 | Grain neighborhoods, black diamond, flourite red, depth-gated anoxic | pending | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Coarse/fine grain mask, 2 new substrate profiles, 3-cell anoxic floor |
| 216, 223, 237, 247 | Lips, adipose fins, yolk-sac newborns, nostrils | pending | `check_warnings.sh` (0 warnings) | Static micro-anatomy cells on `fish.gd` (0 new moving voxels) |
| 267–268, 275, 278 | Stem phyllotaxis, apex clusters, hairgrass arcs, tapered petioles | pending | `check_warnings.sh` (0 warnings) | Opposite/alternate/whorled stems, dense apex, arched needles, half-step stalks |
| 388–389, 399, 406 | Near-glass fade, photo grids, paused desat, Home hero ease | pending | `shader_check.gd` (52/52), `check_warnings.sh` (0 warnings) | Camera glass fade, thirds/golden grids, paused grade, `KEY_HOME` hero ease |

## Reduced-Motion Gate Ledger (#354 / #474)

Cross-section motion items and their `AccessibilityRuntime` gates (audit: `smoke_motion_audit.gd` plus per-feature smokes).

| Item | § | Motion | Gate |
|------|---|--------|------|
| 040 | §02 | Feed splash beads (0.3 s droplets) | Skip spawn when `AccessibilityRuntime.reduced_motion_enabled()` (backlog — not wired) |
| 095 | §03 | Lights-on exposure adaptation (~2 s) | `AccessibilityRuntime.reduced_motion_enabled()` → instant grade (`lights_on_adapt` stays 0; shader in `palette_quantize.gdshader`) |
| 098 | §03 | Opt-in fluorescent tube flicker | `LightingRig.fluorescent_flicker_gain(..., AccessibilityRuntime.reduced_motion_enabled())` |
| 220 | §07 | Operculum breathing cheek pulse | Shader phase in `fauna_mm_common.gdshaderinc` (#220); amplitude fixed tiny (no separate RM uniform) |
| 330 | §10 | Stringy fish-waste trail | `WasteParticle.stringy_trail_scale(AccessibilityRuntime.reduced_motion_enabled())` + `_stringy_active()` |
| 395 | §12 | Fullscreen/window crossfade (0.2 s) | `AccessibilityRuntime.reduced_motion_enabled()` → instant toggle (backlog — not wired) |
| 407 | §12 | Idle HUD chrome fade (60 s) | Instant `modulate` assign in `main.gd` (no slide tween); backlog item |
| 446 | §13 | Panel edge slide enter/exit | `PanelTheme.transition_panel` → `AccessibilityRuntime.reduced_motion_enabled()` (fade-only, no slide/scale) |
| 461 | §13 | Mobile idle dim + chrome nudge | `mobile_hud.gd` `_tween_dim`: `AccessibilityRuntime.reduced_motion_enabled()` → 0.08 s fade, no 4 px slide |

- **Wave 20 (`#028`, `#059`, `#093`, `#214`, `#228`, `#244`, `#248`, `#290`, `#292`, `#294`, `#295`, `#302`, `#303`, `#304`, `#306`)** — 15 items shipped (`371 / 500`): shrimp compound eyes/berried/saddles/rostrum (`shrimp.gd`), fish catchlight/veil-depth/counter-shading/eye-placement (`fish.gd`, `fish_voxel.gd`, `fish_anatomy_table.gd`, `fish_species_data.gd`), plant senescent holes/cut planes/underside ribs/bolbitis (`plant.gd`, `leaf_shapes.gd`), water 4-term wave spectrum (`water.gdshader`), curved-vessel lens caustic (`substrate_opaque.gdshader`), and open-water glint cap probe (`dev/glint_cap_probe.gd`). Verified: 52/52 shaders PASS, 940 scripts / 0 warnings, `glint_cap_probe` 5/5 PASS.

- **Wave 21 (`#138`, `#140`, `#141`, `#146`, `#296`, `#299`, `#300`, `#308`, `#319`, `#322`, `#361`, `#362`, `#366`, `#371`, `#372`, `#378`)** — 16 items shipped (`387 / 500`): room/stand clutter props (`world.gd`), ramshorn planispiral/translucency + nerite/mystery egg clutches + hydra tentacle chains (`snail.gd`, `hydra_fresh.gd`, `coral.gd`), terrace retaining walls/worn path/glass-line grains/organic film pads (`terrain_voxel_grid.gd`), true pinnate + 60-species constructor coverage + plant form smoke (`leaf_shapes.gd`, `real_species_library.gd`, `smoke_plant_form.gd`). Verified: 942 scripts / 0 warnings, `smoke_plant_form` 233/233 PASS, `smoke_substrate_relief` 73/73 PASS.

- **Wave 22 (`#117`, `#120`, `#145`, `#148`, `#150`, `#151`, `#152`, `#280`, `#291`, `#305`, `#323`, `#356`, `#368`, `#379`)** — 14 items shipped (`401 / 500` — crossed 400!): catenary airline sag + fixture cable drop + dimensional backdrop + window parallax + breathing curtains (`world.gd`), persistent dig pits + flow cap erosion + rosette root lift + dawn snail furrows + flow sand ripples (`terrain_voxel_grid.gd`), ghost-white decaying shrimp molts (`shrimp.gd`), fry glint cell (`fish.gd`), 9-species juvenile/heterophylly forms (`real_species_library.gd`), and visible crypt-melt droop/translucency shed phase (`plant.gd`). Verified: 942 scripts / 0 warnings, `smoke_plant_form` 233/233 PASS, `smoke_substrate_relief` 73/73 PASS.

- **Wave 23 (`#034`, `#039`, `#040`, `#071`, `#142`, `#143`, `#149`, `#163`, `#164`, `#195`, `#196`, `#202`, `#415`, `#422`, `#469`)** — 15 items shipped (`416 / 500`, first-try clean sweep): film wake gap (`surface_ripple.gdshader`), dorsal V-ripple + feed splash beads (`surface_wake_fx.gd`), macro LED dot matrix (`fixture_led_emissive.gdshader`), glass strata band + mulm berms + power-law pebbles + tunnel doors + snail cones (`terrain_voxel_grid.gd`), wood waterline wet band + base burial (`driftwood_form.gd`, `wood_kinds.gd`, `stone_form.gd`), composition report (`dev/footprint_probe.gd`), HUD cluster tokens + `panel_card()` chrome + unified hover-name outlines (`panel_theme.gd`, `main.gd`). Verified: 53/53 shaders PASS, 943 scripts / 0 warnings, `smoke_substrate_relief` 73/73 PASS.

- **Wave 24 (`#032`, `#038`, `#041`, `#055`, `#056`, `#069`, `#070`, `#073`, `#082`, `#129`, `#137`, `#144`, `#147`, `#156`, `#167`, `#173`, `#335`, `#336`, `#337`, `#340`, `#343`)** — 21 items shipped (`437 / 500`): persistent outflow foam + surface bubble rafts/merge/pop + lid drip rings (`surface_wake_fx.gd`), open sand foreground + leaf litter + gas burp + glass root tabs + aged waste sink + burrow doors (`terrain_voxel_grid.gd`), 32×16 smoothed canopy + live floater dapple + scotopic moonlight + fixture-off truth + brace shadow bands (`world.gd`), pearling physics/releases + bubble-column entrainment + hardscape eddy orbits + pellet crumb clouds (`particle_micro_fx.gd`, `mote.gdshader`). Verified: 53/53 shaders PASS, 944 scripts / 0 warnings, `smoke_substrate_relief` 73/73 PASS.

- **Wave 25 (`#042`, `#051`, `#097`, `#125`, `#297`, `#298`, `#332`, `#338`, `#344`, `#345`, `#346`, `#349`, `#350`, `#351`, `#375`, `#376`, `#377`)** — 17 items shipped (`454 / 500` — past 90%!): floc clumps + CO2 mist + grazing dots + leaf fragments + tannin wisps + pour swirl + tool wake + film specks (`particle_micro_fx.gd`), evaporation ghost line + squeegee wipe clear + followed-fish ceiling ghost (`glass.gdshader`, `surface_wake_fx.gd`), epiphyte anchor grip + fern plantlet drift (`plant.gd`), traveling window sun patch + visible sponge/HOB/canister filtration + glass lily pipes + window-shaft room dust (`world.gd`). Verified: 53/53 shaders PASS, 944 scripts / 0 warnings.

- **Wave 26 (`#061`, `#063`, `#187`, `#209`, `#259`, `#271`, `#398`, `#400`, `#401`, `#424`, `#486`)** — 11 items shipped (`465 / 500`): capsule fish + hardscape footprint shadows (`substrate_opaque.gdshader`, `world.gd`), boot settle curtain + 2× captioned photo export (`main.gd`), saved slot card thumbnails (`tank_menu.gd`), christmas/weeping/flame moss constructors (`leaf_shapes.gd`), octagonal driftwood + Potato tier box gate (`driftwood_form.gd`), 76-species silhouette dedupe smoke (`smoke_species_silhouette.gd`), 100% plant coverage assertion (`smoke_plant_form.gd`), and failing UI token gate (`smoke_ui_theme_tokens.gd`). Verified: 53/53 shaders PASS, 945 scripts / 0 warnings, `smoke_plant_form` 234/234 PASS, `smoke_species_silhouette` 3/3 PASS.

- **Wave 27 (`#048`, `#107`, `#128`, `#158`, `#170`, `#172`, `#185`, `#383`)** — 8 major L/M items shipped (`473 / 500`): hinged vessel hood (`world.gd`), seed-deterministic generative iwagumi solver (`world.gd`), sphere-bowl radial lens distortion (`palette_quantize.gdshader`), angle-of-repose trickle relaxation (`terrain_voxel_grid.gd`), 18-scenario biotope substrate audit (`scenario_picker.gd`), 4-side island relief + repose smoke (`smoke_substrate_relief.gd`), pixel-snap HUD quantization (`panel_theme.gd`), and visible water-change choreography (`surface_wake_fx.gd`). Verified: 53/53 shaders PASS, 945 scripts / 0 warnings, `smoke_substrate_relief` 301/301 PASS.

- **Wave 28 (`#116`, `#382`, `#409`, `#494`, `#495`, `#496`, `#497`)** — 7 items shipped (`480 / 500` — 96%, all code items complete!): rim-mounted HOB filter housing/intake/waterfall return lip feeding #031/#032 (`world.gd`), worst-five species readable `adult_voxel_scale` +12% floor (`tank_config.gd`), panel-matrix capture harness (`dev/ui_capture.gd`), `VISUAL_DIRECTIONS_20.md` #8/#9/#10 close-out, and #494/#495/#496 overlap/BEAUTY/HOLISTIC reconciliation logged. Verified: 945 scripts / 0 warnings.
