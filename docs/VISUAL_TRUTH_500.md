# VISUAL_TRUTH_500 — so real and perfect it hurts

**What this is.** 500 Composer-facing visual items (form, light, vessel, UI
tokens, display seam), written 2026-12-09 against v0.2.54. Scope is **visuals,
layout, form, and display only** — no sim, mind, or audio changes. The goal is
the moment a screenshot gets mistaken for a photo of a real tank, and the
moment the UI stops having a single unconsidered pixel. Grounded in a four-way
code audit (render pipeline + shaders, world geometry, UI/theme/display, older
visual backlogs). Line numbers drift — **match by symbol name**.

**Status.** **494 / 500** shipped (6 open). Face summary, remaining-item
blockers, and per-item evidence:
[VISUAL_TRUTH_LEDGER.md](VISUAL_TRUTH_LEDGER.md). Doc map and live operational
counts: [INDEX.md](INDEX.md). Open after this pass: `#470` UI matrix, `#485`
roster (running), `#490` photo portfolio, `#491` blind test, `#493` suite
timing, `#499` final look — mostly human/long-capture.

**How to use it.** One item per commit. Grep the overlap table before building;
foundations (§01) first; look at captures via `scripts/dev_run.sh`. Do **not**
mass-tick. When an item ships, tick it here and file a ledger row.

## Where this doc sits (read before working)

The older visual campaigns are not dead; they own territory. **Grep before
building.** If an item here turns out to exist, or is owned by an open item in
another doc, tick it as `[x] (already shipped: DOC #N)` or
`[x] (owned by: DOC #N — done there)` and move on.

| Doc | State | What it owns (do the work THERE, not here) |
|---|---|---|
| `BEAUTY_2000/` | 438 open / 1562 done | Watercolor/pigment materials (0266–0400), look QA sheets, look registry UI (0035–0100), camera framing/follow/zoom sheets (1610–1700), UI token *sketches* (1701–1800), species signature paint |
| `VISUAL_POLISH_200_IDEAS.md` | 69 open | Chip/rail editorial cut (#168–185), lid condensation (#66), tannin stain (#99), stress/spawn colour (#124–130), night LUT, quantize polish (#146–165) |
| `HOLISTIC_FINISHING_PLAN_400.md` | §2–§4, §8 partly open | Substrate scars/roots/grazing (#063–079), wood age, stone *palette* family, contact shading, camera perch/tour (#026–039), leaf age/deficiency (§8) |
| `REAL_TANK_FIDELITY_200.md`, `AESTHETICS_IDEAS.md` | fully shipped | Do not rebuild their ground |
| `CREATURE_MOTION_700.md` | motion | **All body motion.** Nothing here animates a creature |
| `PLANT_NATURALISM_1000_IDEAS.md` | growth/ecology | Growth over time. Items here are static FORM constructors only |

What THIS doc owns, that nothing else does: the **form of things** (geometry
construction — substrate beds, rock/wood generators, fish silhouettes, leaf
architecture), the **physics-of-light fakes** the mobile renderer can afford
(analytic shadows, caustic focusing, refraction-free interface tricks), the
**vessel truth kit** (silicone, trim, rims, equipment), the **UI token law**
(auditable, smoke-gated), and the **display seam** (VD #8/#9/#10, which
`VISUAL_DIRECTIONS_20.md` explicitly left unowned).

## Decisions inherited (do not reopen per item)

- **Pixel is the default and is not changed by looks.** `style-guide/STYLE_GUIDE.md`
  §1–8 bind it. The pixel look must render exactly as before unless an item
  says otherwise and the baseline diff proves the change is the intended one.
- **Looks are post passes.** No second 3D render of `World`. Mobile renderer:
  no `hint_screen_texture` in spatial shaders, no volumetric fog, no SDFGI,
  MSAA off on macOS. All tank materials stay `unshaded`; light is
  `beam_cone.gdshaderinc` + friends. New "shadows" are **analytic**, computed
  in the existing material shaders — never Godot shadow maps.
- **Cubes stay.** No imported meshes. Procedural `SurfaceTool`/voxel generation
  is the house method and is allowed (bowls already do it). **No new moving
  voxels per fish** (`docs/MOTION_BUDGET.md`); static detail voxels, half-voxel
  *placement* offsets, scale changes on existing voxels, and shader-space detail
  are all fine.
- No comments in `project.godot`. New shader globals go in `[shader_globals]`
  comment-free. New `class_name` → editor rescan before headless runs.
- New smokes use `TestSupport.Suite`; helpers never named `smoke_*`.
- Base app stays under 500 MB. Motion added by any item respects
  `AccessibilityRuntime.reduced_motion_enabled()`.
- Pigment state is cosmetic and never saved.

## Item format

`- [ ] **NNN [P# E] Title.** What to change and where.`

- `P1` foundation or large visible gain, `P2` clear gain, `P3` flourish.
- `S` under an hour, `M` an afternoon, `L` more than a day. For `L`, write a
  short plan and confirm it first.
- An item is done when the named change exists, the section's **Verify** step
  runs clean, nothing in **Guards** regressed, and a capture was *looked at*.
  Then tick it and commit: `VISUAL_TRUTH_500 #NNN <title>`.

## How Composer works this list

1. **One item per commit.** Read the files the item names before editing.
2. **Grep the overlap table first** for anything that smells pre-owned.
3. **Foundations first.** §01 in order; §02–§06 depend on pieces of it.
   §13 (UI) is an independent lane and can interleave. §14 runs last.
4. **Look at it.** Every visual item ends with a capture through
   `scripts/dev_run.sh` (isolated user data). Judge the PNG, not the assertion.
   Record the capture path + a one-line verdict in
   `docs/VISUAL_TRUTH_LEDGER.md` (created by item 016).

**If Composer only does five:** 001 (surface field), 002 (soft-shadow include),
003 (palette bypass), 005 (UI token smoke), 009 (half-voxel offsets). Everything
downstream leans on these.

## Guards (true after every item)

- `./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/compile_check.gd` → zero failures.
- `./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/shader_check.gd` → every shader parses.
- `./scripts/check_warnings.sh` stays at zero warnings.
- `scripts/run_smokes.sh` shows no new failure; `scripts/smoke_baseline.txt` stays empty.
- Pixel look unchanged except where an item explicitly touches it (prove with `tools/look_diff.py`).
- `dev/footprint_probe.gd` clean after any geometry item.
- Frame cost: `dev/look_cost_probe.gd` median unchanged ±5% unless the item budgets otherwise.

## Verify commands

```bash
./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/compile_check.gd
./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/shader_check.gd
scripts/dev_run.sh --path shaders-godot/godot-project res://dev/inspect.tscn -- settle=240
VISUAL_CAPTURE_SCENARIO=valli_jungle scripts/dev_run.sh --path shaders-godot/godot-project res://dev/visual_capture.tscn
scripts/visual_baseline_matrix.sh
scripts/run_smokes.sh --include form   # §05–§09 smokes adopt the word "form"
```

---

## §01 Foundations & instruments (001–020)

The enablers. Several publish new shared state (a surface-slope texture, a
shadow include, a camera kit, a token smoke) that dozens of later items read.

- [x] **001 [P1 L] Surface slope field.** Publish a 128×72 RG16F texture of the water-surface height + slope (`iaq_surface_tex`, global like `iaq_flow_tex`), generated on GPU from the same wave terms `water.gdshader` uses, in a new `scripts/surface_field.gd` ticked by `world.gd` beside `_publish_flow_texture`. Caustics, Snell's window, foam, meniscus, and specular items all read it. Plan first.
- [x] **002 [P1 L] Analytic soft-shadow include.** New `shaders/soft_shadow.gdshaderinc`: capsule/ellipse projections from a small uniform array (positions + radii + lengths), soft-union combined. Replace the 12/32-point blob-disk lists in `substrate_caustic.gdshader` as the first consumer; keep the uniform upload path in `world.gd`. Plan first.
- [x] **003 [P1 M] Palette bypass pass.** The TODO at `main.gd` `_apply_render_config` (≈ line 2964): a true no-quantize shader variant for `PostDisplay` so a "photo" grading path exists. Dither 0 must mean *no palette search*, not a hidden snap.
- [x] **004 [P1 M] Form-review camera kit.** `dev/inspect.gd` gains four shots: glass-corner macro, substrate cross-section face-on, under-surface tilt, and top-down; plus an `-- ortho` flag (orthographic elevation). All form items verify through these.
- [x] **005 [P1 M] UI token smoke.** `scripts/smoke_ui_theme_tokens.gd`: static source scan of panel scripts for `set_corner_radius_all(<literal>)` and `Color(0.`-style hardcodes outside `panel_theme.gd`, against an explicit allowlist. Starts as a report; flips to gate when §13 sweeps land.
- [x] **006 [P1 S] Nav icon bake path.** Editor script that renders `ui_nav_icons.gd` 12×12 patterns to PNGs in `assets/ui/nav/` (currently an **empty directory**; the drawn-icon system from v0.2.40 has **zero callers**). Import nearest-filtered. §13 wires them in.
- [x] **007 [P1 M] Silhouette budget probe.** `dev/silhouette_probe.gd` (owns VD #9): headless, measures on-screen pixel height of each of the 76 species at the default camera radius; writes a table. No judgement yet — item 382 acts on it.
- [x] **008 [P1 S] Per-item diff ritual.** `scripts/visual_item_diff.sh <item#>`: wraps `dev_run.sh` capture + `tools/look_diff.py` against the last baseline, writing to `output/visual_truth/NNN/`. Every item's verdict capture uses it.
- [x] **009 [P1 M] Half-voxel placement offsets.** `FaunaVoxelBuilder.add_voxel` and the plant builders accept quarter/half-cell positional offsets (positions are already free floats — formalize and document the idiom). Silhouette-rounding items in §07–§08 depend on it. Zero cost: same instance count.
- [x] **010 [P1 M] Procedural form-mesh helper.** `scripts/form_mesh.gd`: superellipsoid + rounded-prism `SurfaceTool` generators with face-count budgets (house method, not imports). Consumers: river stones (179), bowl rims (113), props.
- [x] **011 [P2 S] Fixture beam constants table.** Consolidate beam length/width/penumbra per fixture type (`bar`/`spotlight`/`gooseneck`) into `lighting_rig.gd` as one table; `_build_light_fixture` (`world.gd:7575`) and `beam_cone.gdshaderinc` uploads read it.
- [x] **012 [P2 M] Scenario hero-framing table.** Each of the `scenario_picker.gd` `SCENARIOS` (44 as of v0.2.56) gains `hero_cam` (yaw, pitch, radius, height). Item 386 applies it as the default framing; §14 reviews the full roster (483).
- [x] **013 [P2 S] Form-detail tier.** `TankConfig.form_detail` (0–2), defaulted from the existing perf tier: gates the denser geometry of §05–§06 so potato devices keep current meshes.
- [x] **014 [P2 S] Section baseline rows.** `scripts/visual_truth_row.sh <section>`: captures the fixed shot set for one section of this doc before work starts, so diffs have an anchor.
- [x] **015 [P2 M] One panel-chrome builder.** `PanelTheme.panel_card()` — single constructor for the standard card (stylebox, margins, header rule) that §13 sweeps migrate panels onto.
- [x] **016 [P1 S] The ledger.** Create `docs/VISUAL_TRUTH_LEDGER.md` (mirrors `HOLISTIC_FINISHING_LEDGER.md` shape): item → capture path → one-line verdict. Evidence, not vibes.
- [x] **017 [P1 M] No flat beds.** `_build_substrate` (`world.gd:3624`) applies the profile's `slope_hint` even when no scenario `terrain_relief` preset exists — a gentle back-high grade becomes the floor's resting state, not a flat slab.
- [x] **018 [P2 M] Stone generator scaffold.** `scripts/stone_form.gd`: takes `stone_kinds.gd` kind + size + seed, returns a voxel cluster spec (multi-box composite with half-voxel chipping). §06 fills in per-kind character.
- [x] **019 [P2 M] Wood cross-sections.** `driftwood_form.gd` limbs become octagonal prisms (two extra chamfer boxes per segment) instead of square tubes; taper continues to the tip. Footprint probe gates it.
- [x] **020 [P2 S] Fish form spec sheet.** One page `docs/FISH_FORM_SPEC.md`: per-family silhouette proportions (eye height, snout length, body depth, peduncle width) distilled from `docs/MOTION_REFERENCE.md`. §07 items cite rows instead of guessing.

## §02 Water as a medium (021–060)

The audit's blunt finding: screen-space refraction was deleted (it never ran on
mobile — `water.gdshader` ≈ lines 61–82), depth fog is posterized bands, foam is
a one-shot particle, and caustics are Worley noise that ignores the actual
surface. These items make the water *optically* coherent without screen reads.
**Dodge:** chemistry tints/turbidity (BEAUTY 0677–0680), waterline *legibility*
(HOLISTIC 058), watercolor pigment physics (BEAUTY 02) are owned elsewhere.

- [x] **021 [P1 M] Caustics focus from the real surface.** `caustics.gdshader` samples `iaq_surface_tex` (001): brightness concentrates where slope converges, instead of free-running Worley. Keep the baked-texture path as the potato fallback.
- [x] **022 [P1 S] One surface, one floor.** `substrate_caustic.gdshader` reads the same field so floor and hardscape caustics agree with the cap's wave phase — no more two uncorrelated patterns.
- [x] **023 [P2 M] Snell's window.** Under-surface camera: bright circular window overhead (~97° cone), total-internal-reflection darkening beyond it. Computed in `water.gdshader`'s underside path from view angle; no screen texture.
- [x] **024 [P1 M] Waterline shear.** `fauna_mm_common.gdshaderinc` vertex stage: body parts above the waterline shift laterally ~0.3 voxel relative to submerged parts — the classic "pencil bent at the surface" cue, free of refraction tech.
- [x] **025 [P2 M] Stems double at the surface.** Same shear for plant stems crossing the waterline (`foliage_mm.gdshader` vertex), with a 1-cell ghost offset band right at the line.
- [x] **026 [P1 M] Continuous depth fog.** Replace the posterized fog bands in `water.gdshader` with a smooth exponential falloff + per-channel extinction, dithered so the palette still holds. The bands read as a *toy* tell at every distance.
- [x] **027 [P2 S] Red dies first.** Tune the extinction constants in `palette_tint.gdshaderinc`'s water-column path so red attenuates ~3× faster than blue-green with depth — the single strongest "real water" colour cue.
- [x] **028 [P1 M] Wave spectrum.** `water.gdshader`'s two analytic waves become a 4-term sum with amplitudes on a spectrum and direction biased by the filter-outflow vector. Feed the same terms into 001 so everything agrees.
- [x] **029 [P2 S] Floaters damp ripples.** Ripple/wave amplitude in the surface field multiplied down under floater cover (cover fraction already drives caustic holes — reuse that mask).
- [x] **030 [P2 S] Rings start where the pellet lands.** `surface_ripple.gdshader` ring origins come from actual feed entry points instead of generic centers; decay by floater cover (029).
- [x] **031 [P2 S] Outflow standing wedge.** Persistent small standing-ripple wedge in the surface field at the filter return position, amplitude tied to filter strength.
- [x] **032 [P1 M] Persistent outflow foam.** Small foam strip mesh at the return: bubbles accumulate, drift, pop over tens of seconds, fed continuously — not only the `ChangeFoam` one-shot (`world.gd:10825`). Strength follows agitation.
- [x] **033 [P2 M] Scum drifts to the dead corner.** Protein-film intensity (uniform exists, driven from `world.gd:1694`) becomes spatial: film accumulates where `iaq_flow_tex` surface velocity is lowest, visibly collecting in one corner.
- [x] **034 [P2 S] Film breaks in a wake.** A surfacing fish clears a trailing gap through the film (stamp into the film mask; heals over minutes).
- [x] **035 [P2 S] Heater shimmer is a column.** The existing heater-shimmer term localizes to a vertical wobble column above the heater's actual position (pass `heater_pos` uniform) instead of acting tank-wide.
- [x] **036 [P2 M] Micro-bubble haze after a water change.** In-volume fine bubble fog (shader density term, not particles) that clears over ~10 minutes — the thing every real tank does and no screenshot of ours has ever shown.
- [x] **037 [P2 S] Bubbles are lenses.** `bubble.gdshader`: rim darkening + bright center from sphere normals (fake refraction), one bright specular point opposite the key light.
- [x] **038 [P2 M] Bubbles linger and raft.** Risen bubbles survive 1–3 s at the surface, slide along the surface flow, merge into small rafts, then pop (mesh sprites at the surface plane; cap ~24).
- [x] **039 [P3 S] Dorsal wake.** A fish breaking the surface drags a V-ripple (two ring spawns offset behind motion dir into 030's system).
- [x] **040 [P3 S] Feed splash beads.** 2–4 tiny above-surface droplets for 0.3 s when food hits water. Reduced-motion: skip.
- [x] **041 [P3 S] Drip rings under the lid.** Lidded vessels (style 6): occasional condensation drop falls and rings the surface. (The *lid droplets themselves* are VISUAL_POLISH #66 — only the fall + ring live here.)
- [x] **042 [P2 M] Evaporation line.** The waterline level drops ~1 mm/day of tank time; water-change care restores it. Old level leaves a faint ghost line on the glass until wiped (distinct from the static mineral/scum uniforms already in `glass.gdshader`).
- [x] **043 [P3 S] Floater dimples.** Water-surface tension dimple (slight dark ring) under each floater cluster in the surface field.
- [x] **044 [P2 M] Under-surface mirror fallback.** The `under_screen_tex` mirror in `water.gdshader` is Metal-fragile; add an analytic fallback (mirror of beam/fixture highlights only) selected when the texture path is unavailable.
- [x] **045 [P2 S] Side veil earns its value.** `side_veil` (default 0.42) becomes dynamic: clearer in an established, filtered tank; veiled when new or disturbed. One curve in `world.gd`'s water param push.
- [x] **046 [P3 S] Flow lanes.** At high suspended-particle load, fine motes align into faint streaks along `iaq_flow_tex` — flow becomes *visible* exactly when the water is dirty enough to show it.
- [x] **047 [P2 S] Glare stretches along waves.** The fixture's specular streak on the surface elongates along the dominant wave direction (field 001), not a static blob.
- [x] **048 [P2 L] Visible water change.** During the water-change care action: waterline visibly descends and refills, exposed glass keeps a wet sheen band, tall stems slump above the falling line and recover. Plan first; it touches care flow timing.
- [x] **049 [P3 S] Rolling boil.** Strong airstones dome the surface field directly above the column (small persistent bump + extra ripple emission).
- [x] **050 [P3 S] Thermocline shimmer.** First minutes after the heater engages in a cold tank: a faint horizontal shimmer line at mid-height that dissolves as the tank mixes.
- [x] **051 [P3 M] Ceiling ghost.** The followed fish gets a dim inverted ghost quad mirrored above the surface plane when near it (total internal reflection of bright bodies — one fish only, follow mode only).
- [x] **052 [P2 S] Meniscus everywhere.** The glass-contact meniscus brightening (`water.gdshader` ≈ 766–773, corners ≈ 854–857) extends correctly to cylinder and sphere vessels (currently box-tuned).
- [x] **053 [P2 S] Pixel-look fog quantize.** The new continuous fog (026) quantizes through a `leaf_hold.gdshaderinc`-style step in the pixel look so it bands *on palette terms*, not on float terms.
- [x] **054 [P3 S] Sparkle budget.** Rare 1–2 px specular glints in open water at high light (palette-safe, shared budget with 162; cap enforced by one constant).
- [x] **055 [P2 S] Pearling physics read.** Pearling bubbles (pooled `GPUParticles3D`, pool 22) rise with size-dependent speed and a slight wobble — currently uniform and straight.
- [x] **056 [P3 S] Bubble entrainment.** Motes within ~0.3 of a bubble column get drawn upward briefly (sample column positions in the mote shader).
- [x] **057 [P2 S] TIR side brightening.** Steep-angle views through side panes brighten with the existing TIR term — audit it against the new surface field so grazing shots stop looking like air.
- [x] **058 [P3 S] Dusty vs clean surface.** A surface-cleanliness scalar (driven by agitation + skim state) scales film, dust lanes (033), and glare sharpness (047) together.
- [x] **059 [P3 S] Open-water glint cap probe.** `dev/` probe prints glint counts per frame so 054's budget is measurable, not vibes.
- [x] **060 [P1 S] Surface-field smoke.** `scripts/smoke_water_surface_field.gd`: asserts `iaq_surface_tex` publishes, values in range, damping under floaters (029), and the wedge (031) appears when a filter is set.

## §03 Light & shadow (061–100)

Every tank material is `unshaded`; all Godot lights run `shadow_enabled=false`
by design (Metal/mobile). The floor's only depth cue is a list of blob disks
(`substrate_caustic.gdshader` comment at ≈ line 63). These items build the
shadow language analytically on 002. **Dodge:** hardscape *contact* shading is
HOLISTIC #067; night *biological legibility* is HOLISTIC #053; night LUT is
VISUAL_POLISH #72.

- [x] **061 [P1 M] Fish shadows are capsules.** First 002 consumer beyond the floor swap: per-fish soft ellipse/capsule shadows on the substrate, elongated along heading, sized by species scale. Replaces the circular blobs that make every fish read as a marble.
- [x] **062 [P1 M] Shadows land on leaves.** `foliage.gdshader` / `foliage_mm.gdshader` sample `soft_shadow.gdshaderinc` too: a fish passing over a sword leaf darkens it. The single cheapest "things exist in one space" cue we don't have.
- [x] **063 [P1 M] Hardscape shadows have footprints.** Wood/stone shadow shapes come from projected corner sets (soft-union of 2–4 capsules per piece) instead of one disk per object. Upload path beside the existing point list in `world.gd`.
- [x] **064 [P2 M] Shadows follow the sun.** Shadow offset direction + length track the day cycle's sun elevation (long west at dawn, tight at noon, long east at dusk) via one shared uniform from the ToD anchors in `main.gd`.
- [x] **065 [P2 S] Penumbra per fixture.** `beam_cone.gdshaderinc` edge softness becomes per-fixture-type penumbra width from 011's table (bar soft, spotlight crisp, gooseneck mid).
- [x] **066 [P2 S] Beam matches the bar.** Bar-fixture beam length equals the actual bar mesh length per vessel (currently one size); `_build_light_fixture` (`world.gd:7575`) passes it through 011.
- [x] **067 [P2 S] Gooseneck pool offsets.** Gooseneck fixtures light an elliptical off-center pool matching the head's bend, not a centered cone.
- [x] **068 [P2 S] Spotlight rim + spill.** Spotlight type: harder-edged circular pool plus a dim wide spill term, so the two-zone look of a real pendant reads.
- [x] **069 [P1 M] Canopy occlusion grows up.** The 16×8 canopy density map doubles to 32×16 with temporal smoothing — kills the shimmering dapple blocks under dense plant mass.
- [x] **070 [P2 S] Dapple drifts with the floaters.** Floater shadow holes in the caustic/canopy mask move with actual floater drift positions instead of a static pattern.
- [x] **071 [P3 S] LED dots at macro.** Within macro radius, the fixture's emissive panel resolves into discrete LED dots (shader-space grid on the emissive quad), invisible at normal distance.
- [x] **072 [P2 M] Retire the gradient fake.** `voxel.gdshader` (≈ line 16) fakes night fixture light as a vertical gradient; replace with an analytic distance term from the actual bar position so hardscape near the light is lit, far is not.
- [x] **073 [P2 M] Moonlight is a pool, night is grey.** Tighten the `moonlight` path: a cool narrow pool under the moon beam; everything outside falls toward scotopic desaturation (tune `_ENV_AMBIENT_NIGHT=0.04` companions in `world.gd` ≈ 580).
- [x] **074 [P1 M] A shoulder, not a ceiling.** Tonemap is Linear (`main.tscn` Environment); `highlight_rolloff` becomes a proper filmic shoulder curve in `look_common.gdshaderinc` so speculars roll instead of clip — the painterly looks inherit it too.
- [x] **075 [P2 S] Sun catch rides the day.** `FAUNA_CATCH_OPACITY` (0.22 in `fauna_reflection.gdshaderinc`) modulates with sun elevation: fish backs flash at midday angles, go matte at dusk.
- [x] **076 [P3 S] Rim light at night.** Top glass edges catch a thin bright line from the fixture after dark (glass shader term gated by night + fixture state).
- [x] **077 [P2 S] Corner AO.** Darken the water column + substrate junction in the base corners (analytic corner term in `water.gdshader` / `substrate_opaque.gdshader`) — boxes of water read hollow without it.
- [x] **078 [P2 M] God-ray occluders earn their eight slots.** `god_ray.gdshader`'s fish-occluder array (8) gets nearest-to-beam sorting and per-size soft widths; big fish cut rays visibly, small ones dim them.
- [x] **079 [P2 S] Rays need dust.** God-ray visibility scales with local mote density — shafts appear *because* there is something to light, which is why real shafts come and go.
- [x] **080 [P2 S] Beam temperature ramp.** Beam colour runs 2700 K→6500 K across the `_TOD_DAWN/DAY/DUSK/NIGHT` anchors (one ramp constant set in `main.gd`'s tint push), so dawn light is *warm*, not just dim.
- [x] **081 [P3 S] Clouds pass.** When the room window weather runs overcast, beam energy dips slowly (±8 % over tens of seconds) — the tank answers the sky.
- [x] **082 [P2 M] Fixture-off truth.** With the fixture off in daytime, the tank is lit only by room ambient: silhouettes readable, colours muted, glass reflections dominant. Audit the state end-to-end; it currently half-exists.
- [x] **083 [P3 S] Backlight halo discipline.** `backlight.gdshaderinc` halo tightens so backlit plant glow hugs the leaf tops near the light rather than washing the upper third.
- [x] **084 [P3 S] Front fill option.** Scenario-level 10 % front fill term (second faint beam direction) for display-style scenarios; default off.
- [x] **085 [P2 S] Murky water, weak shadows.** Shadow opacity from 002 scales down with turbidity/veil so shadows and water state never contradict.
- [x] **086 [P2 S] Caustics conserve energy.** As 021's pattern focuses, total brightness stays constant (bright cells narrow *and* intensify; dim field compensates) — focused caustics stop looking additive-cheap.
- [x] **087 [P3 S] The bar in the mirror.** Top-down and high camera angles show the fixture's reflection as a defined bar on the surface (surface field specular aligned to fixture geometry), not a generic sheen.
- [x] **088 [P3 S] Noon perimeter band.** Rim/trim and center braces cast a thin shadow band onto the substrate perimeter at high sun (one analytic strip from vessel bounds; pairs with 064).
- [x] **089 [P2 S] Inner leaves are darker.** `foliage_mm.gdshader` darkens by leaf index/depth within a plant's own canopy — self-shading that makes a bush read as volume, not a texture.
- [x] **090 [P2 S] Bellies stay light.** Fauna shading keeps the ventral ramp light even under strong top light (counter-shading response term in `fauna_mm_common.gdshaderinc`), matching how real fish are lit-compensated by their own gradient.
- [x] **091 [P3 S] Sand glints at the hotspots.** Single-cell specular winks on sand profiles exactly where 021's caustic peaks land (budget shared with 054/162).
- [x] **092 [P3 S] Beam cookie.** Beam intensity ripples subtly with the surface field (001) — the column of light breathes with the water.
- [x] **093 [P3 M] Curved vessels focus light.** Sphere/cylinder vessels add a lens-caustic stripe on the floor offset from the beam axis (analytic, vessel-shape gated).
- [x] **094 [P2 S] Key floor per scenario.** `IAQ_KEY_FLOOR` (0.62 in `beam_cone.gdshaderinc`) becomes a per-scenario override — blackwater sits dim, iwagumi sits bright, instead of one global floor.
- [x] **095 [P3 S] Lights-on adaptation.** For ~2 s after lights-on, the frame runs slightly overexposed and settles (exposure-adaptation grade in the post pass; reduced-motion: instant).
- [x] **096 [P3 S] Golden hour choreography.** The 20 minutes before lights-off ramp `sunset_warmth` + shadow length (064) together as one scripted curve instead of two uncoupled uniforms.
- [x] **097 [P3 M] The window patch travels.** The room window's sun patch moves across the floor/wall with ToD and can clip the stand — parallax life behind the tank at zero tank cost.
- [x] **098 [P3 S] Old-tube flicker.** Opt-in fluorescent flicker for retro scenarios: rare 1-frame dips, off by default, hard-gated by reduced motion.
- [x] **099 [P1 S] New light under every look.** Audit 061–096 under all 11 looks: `iaq_look_flat` flattening must still suppress what each look flattens. One capture row per look in the ledger.
- [x] **100 [P1 S] Soft-shadow smoke.** `scripts/smoke_soft_shadow.gd`: shadow include outputs in [0,1], uniform-array caps respected, shadow direction tracks the ToD uniform (064).

## §04 Glass & vessel truth (101–135)

Silicone is currently opaque dark boxes (`_add_glass_silicone_seams`,
`world.gd:5197`, width 0.045); every vessel shares one rim/trim recipe; bowls
are visibly faceted. A real tank's *vesselness* — the thing photos always show —
is the cheapest realism we're missing. **Dodge:** lid condensation droplets
(VISUAL_POLISH #66), watercolor glass policy (BEAUTY 0362–0370).

- [x] **101 [P1 M] Silicone is wet.** New small shader (or `glass.gdshader` variant) for the `SiliconeSeam`/`SiliconeCorner`/`SiliconeBase` boxes: translucent warm grey, fresnel specular catch, slight SSS. The single most photographed detail of a real tank edge.
- [x] **102 [P2 M] Fillet, not slab.** Corner beads become a 3-step half-voxel fillet profile (concave run) instead of one box — the bead *curves* into the join.
- [x] **103 [P3 S] Squeeze-out.** Base bead width varies ±15 % along its run with a seeded noise — hand-applied, not extruded.
- [x] **104 [P2 S] Black or clear silicone.** Per-vessel silicone colour (clear-grey vs black) in `TankConfig.VESSEL_PRESETS`; black for the big braced presets, clear for rimless.
- [x] **105 [P2 M] Rimless means polished.** Rimless presets drop the dark strip entirely: a bright polished top-edge highlight line and visible pane tops. The current universal `RIM_H=0.11` strip marks every tank as the same tank.
- [x] **106 [P2 M] Braces for the big tanks.** Presets ≥ 90 cm get a center cross-brace (and twin braces at 120 cm) via `_add_braced_rim`; braces occlude light (088).
- [x] **107 [P2 L] A real hood.** Vessel style 6 upgrades from flat lid to a hinged hood body: vent slots, feed hatch outline, fixture housed inside (emission through the slot). Plan first.
- [x] **108 [P1 M] Trim kit.** Three trim profiles — black plastic, oak veneer, aluminium — selected per `VESSEL_PRESETS` entry, replacing the one dark strip for trimmed tanks.
- [x] **109 [P2 S] Glass has thickness.** Top pane edges render a double line (inner + outer face edges) — read at every real waterline photo, absent in ours.
- [x] **110 [P2 S] Float glass is green on edge.** End faces of panes tint green (classic float-glass cue) in `glass.gdshader`; acrylic presets skip it.
- [x] **111 [P2 M] Acrylic is its own material.** Column/cube acrylic presets: warmer tint, seamless (no silicone items), larger corner radii, slight internal glow at edges.
- [x] **112 [P1 M] Kill the facets.** Double the ring/segment counts in the cylinder/sphere `SurfaceTool` builds and smooth normals — bowls currently read as gems, not glass. Gate higher density behind `form_detail` (013).
- [x] **113 [P2 S] Rolled lip.** Bowl rims get a small torus ring (010's generator) — the rolled lip every real bowl has.
- [x] **114 [P3 S] Cylinder seam.** Column vessels show one faint vertical seam highlight where the wrap joins.
- [x] **115 [P3 S] Dust above the waterline.** Outer glass above the waterline accumulates faint dust wiped away in arcs (`glass.gdshader` wipe uniforms exist — give them this spatial pattern).
- [x] **116 [P2 L] The filter you can see.** Hang-on-back filter body on the rim for applicable filtration settings: intake tube into the water, return lip with its waterfall ripple patch feeding 031/032. Plan first.
- [x] **117 [P2 M] Airline sag.** Airstone tanks show the airline: pump prop (room) → rim → stone, as a catenary-sagging thin tube path.
- [x] **118 [P2 S] Heaters hang on something.** Heater gets suction-cup discs against the glass and a cable exiting over the rim — currently it floats.
- [x] **119 [P3 S] Thermometer.** A small glass thermometer or stick-on strip prop on the front pane per scenario flag.
- [x] **120 [P3 S] Cable drop.** Fixture power cable drops behind the tank to the stand with sag (static path mesh; pairs with 366).
- [x] **121 [P2 S] Reflections need a lit room.** Gate `screen_reflection` (driven ≈ `world.gd:8120–8130`) by actual room-light level: dark room at night = strong reflections; bright day = faint. Currently a constant.
- [x] **122 [P2 M] Previews tell the truth.** `tank_preview.gdshader` silhouettes match all 17 `VESSEL_PRESETS` (bowl, column, hex, cube…) — the menu card should show the vessel you own.
- [x] **123 [P3 S] Algae magnet.** A magnetic cleaner pair parked on the front pane (inner block + outer handle) as an age-gated prop.
- [x] **124 [P3 S] Feeding ring.** Small floating feed ring prop at the feed point; rings (030) and food spawn inside it when present.
- [x] **125 [P2 S] Wipe the glass.** The glass-wipe care action visibly clears 115's dust arcs, 042's ghost line, and the film patches in squeegee strokes over ~1 s.
- [x] **126 [P3 S] Corners are darker.** Vertical corner joins show the darker double-glass line (two panes seen edge-on through each other).
- [x] **127 [P3 S] One honest chip.** Tanks older than ~60 days may show a single tiny bright chip on the rim (same age-gating idiom as `glass.gdshader` scratches).
- [x] **128 [P3 L] Bowls bend the world.** Inside sphere-vessel silhouettes, the look pass applies a radial distortion so fish seen through the curve stretch at the edges. Region-masked in post (bowl bounds uniform); plan first.
- [x] **129 [P3 S] Braces shadow too.** 106's braces join 088's perimeter shadow band with their own crossing bands at high sun.
- [x] **130 [P3 S] The bottom pane exists.** From low camera angles, show the bottom pane's front edge and the base silicone line under the substrate — tanks currently sit on nothing.
- [x] **131 [P3 S] Corner caps.** Trimmed presets get small plastic corner-cap moldings where trim runs meet.
- [x] **132 [P2 S] How the light sits.** Fixture mounting differs by vessel: clamp arms over rimless, resting feet on trim, housed in hood (107) — one table in `lighting_rig.gd`.
- [x] **133 [P3 S] Two panes, twice the tint.** Looking through a corner (both panes), content picks up doubled glass tint + slight edge doubling — one view-angle term in `glass.gdshader`.
- [x] **134 [P2 S] Cloche speaks glass.** `glass_cloche.gd` adopts the same edge-highlight/green-edge/meniscus language as the tank panes (currently its own dialect).
- [x] **135 [P1 S] Vessel kit smoke.** `scripts/smoke_vessel_trim_kit.gd`: builds all 17 presets; asserts the trim/silicone/fixture-mount selection table resolves for each, footprint probe clean.

## §05 The substrate bed (136–175)

The bed is a grid of 0.4-unit axis-aligned boxes (`TerrainVoxelGrid.CELL_SIZE`),
near-flat unless a scenario preset says otherwise, with mulm as flat chips and
"strata" as a glass-face shader trick. Real beds slope, bank, pile, and wear.
**Dodge:** substrate *scars/roots/grazing trails* are HOLISTIC #063–#070;
detritus *colour* work is VISUAL_POLISH #84–#92. Items here are geometry.
All density gains gate behind `form_detail` (013).

- [x] **136 [P1 M] Slope direction per scenario.** On top of 017's no-flat-beds floor, each of the 18 scenarios names a slope plan (back-high / side bank / island / bowl) in its `terrain_relief`; fill the entries that currently have none.
- [x] **137 [P2 S] Open sand foreground.** Scenario flag for a clean foreground sand wedge kept plant-free — the aquascaper's negative space, currently impossible to guarantee.
- [x] **138 [P2 M] Terraces hold themselves up.** Where bed height steps more than 2 cells, place a retaining line of small stones/wood along the step face (`terrain_voxel_grid.gd` `apply_relief_preset` terrace mode) — unsupported sand cliffs are a toy tell.
- [x] **139 [P2 M] Grain neighborhoods.** Low-frequency mask mixes coarse and fine grain patches across the bed (cell tint + `substrate_grain.gdshaderinc` scale term) instead of one uniform grain everywhere.
- [x] **140 [P3 S] A worn path.** Planted scenarios may carve a lighter, lower path of open sand winding through plant mass (one spline in the relief pass).
- [x] **141 [P2 S] Grains climb the glass.** A single-cell row of grain pile-up along the glass line (slightly raised, slightly darker where wet) — the bed currently meets the pane at a machine edge.
- [x] **142 [P2 M] Strata are real cells.** A 2-cell band at the glass face actually alternates cap and soil cells (geometry), with `TankFidelityRuntime.strata_from_profile` painting the detail — cross-section stops being pure shader fiction.
- [x] **143 [P2 M] Mulm makes berms.** When more than N mulm chips (`add_mulm_voxel`) collect in a low-flow corner (sample `iaq_flow_tex`), merge them into a soft mound silhouette instead of scattered flat chips.
- [x] **144 [P3 M] Leaf litter.** Catappa/oak litter scatter option: flat irregular leaf flakes with curled edges (half-voxel lifts at the rim), browning in place. Blackwater scenarios default on.
- [x] **145 [P2 M] Dig pits persist.** A digging fish leaves actual crater cells that relax back over days (slow `TerrainVoxelGrid` height decay), not an effect that vanishes with the particle.
- [x] **146 [P3 S] Film has organic edges.** `_spawn_substrate_film_voxel` pads get irregular eaten-looking edges (corner cells dropped by seed) — they currently read as green tiles.
- [x] **147 [P3 S] The bed burps.** Occasional gas-pocket bubble escapes from deep soil (`substrate_opaque.gdshader` gas pockets exist): the escaping bubble tilts one cap grain half-voxel as it leaves.
- [x] **148 [P3 S] The cap wears through.** Where flow is strongest, sand cap erodes to show aquasoil beneath (cell recolour patches driven by the flow field).
- [x] **149 [P2 S] Pebbles obey the power law.** Pebble scatter sizes follow a power-law distribution with density rising near hardscape bases — not the current handful of fixed positions.
- [x] **150 [P3 S] Roots lift the bed.** Mature rosette plants raise a subtle bump ring of cells around their crown (root mass displacing substrate).
- [x] **151 [P3 S] Dawn furrows.** Tanks with trumpet snails show faint ridge furrows at dawn that smooth out during the day (tiny height offsets on a few cell rows, time-gated).
- [x] **152 [P2 S] Sand ripples under flow.** Strong outflow sculpts a ripple field into sand profiles (periodic half-cell height offsets aligned to flow direction).
- [x] **153 [P3 S] Fresh beds are fluffy.** New substrate sits ~4 % taller and settles over the first week of tank time.
- [x] **154 [P3 S] Planting leaves a mark.** Placing a plant disturbs a small ring of cells (darker, raised) that fades over a day.
- [x] **155 [P2 S] Vacuum lanes.** The gravel-vac care action leaves visibly cleaner stripes (film/detritus cleared along swept lanes) that repopulate naturally.
- [x] **156 [P3 S] Root tabs go in.** Fert-tab care action shows a small disc pressed in at the glass face for a few minutes before it "dissolves".
- [x] **157 [P2 S] Bank the back.** The rear 20 % of the bed banks higher against the back glass by default (part of 136's plans) — depth-of-field composition for free.
- [x] **158 [P2 S] Islands read from all four sides.** The island relief preset verifies through 004's four angles: mound and slope visible from every inspect direction, not just the front.
- [x] **159 [P3 S] Oolite variance.** `ocean_sand` profile gets brightness-variance patches (bright coral-sand pockets vs duller zones) via the grain mask (139).
- [x] **160 [P3 S] Black diamond.** Sixth `SUBSTRATE_PROFILES` entry: black blasting sand — near-black, sparse single-cell sparkle, crisp grain constants.
- [x] **161 [P3 S] Flourite red.** Seventh profile: red-brown flourite — coarse grain, warm tint pair, slight porosity darkening.
- [x] **162 [P3 S] Wet above the line.** Low-water scenarios show a wet-dry boundary band on emersed substrate and hardscape (darker, specular below the old waterline; dry matte above).
- [x] **163 [P3 S] Tunnels have doors.** Soil tunnels (shader) get actual entrance-hole cells at the glass face where a tunnel meets the pane.
- [x] **164 [P3 S] Snail cones.** Malaysian-trumpet tanks grow tiny 1-cell cone piles near the glass over weeks.
- [x] **165 [P2 S] Keep the front low.** Default relief keeps the front-glass edge of the bed lowest (forced perspective) — enforce in 017's grading pass.
- [x] **166 [P2 S] Strata honesty.** The strata shader's implied depth per column matches the actual terrain height there (pass the height field; no more 3-layer fiction over a 1-cell bed).
- [x] **167 [P3 S] Old waste sinks in.** Waste chips older than a threshold sink half a cell into the grain gaps before mulm conversion — litter stops floating *on* the bed.
- [x] **168 [P2 S] Albedo response per profile.** Each profile gets a beam-response curve (bright sand blooms under direct light, aquasoil stays matte) in `substrate_opaque.gdshader`.
- [x] **169 [P3 S] The cap matures.** Cap colour deepens slightly over months of tank age (established-tank patina on the bed itself).
- [x] **170 [P1 M] Biotope substrate audit.** Walk all 18 scenarios: each names profile + slope plan + litter/pebble flags appropriate to its biotope; fill the gaps and record a capture per scenario in the ledger.
- [x] **171 [P3 S] Anoxic needs depth.** Anoxic dark patches (`substrate_opaque.gdshader`) only appear under columns at least 3 cells deep — shallow beds can't go anaerobic.
- [x] **172 [P3 L] Angle of repose.** Slopes steeper than ~30° relax: grain cells trickle downhill over minutes with a visible trickle. Plan first (touches `TerrainVoxelGrid` dynamics).
- [x] **173 [P3 S] Burrow doors.** Kuhli/burrower scenarios get 1–2 burrow entrance cells at wood bases (dark oval opening; the creature behaviour already exists).
- [x] **174 [P2 S] The bed hugs the hardscape.** Grain mounds pile slightly against stone/wood bases (1-cell skirts) — objects currently sit *on* the bed, not *in* it.
- [x] **175 [P1 S] Relief smoke.** `scripts/smoke_substrate_relief.gd`: no flat default beds (017/136), front edge lowest (165), slope bound (172), strata honesty (166) across all profiles.

## §06 Hardscape form (176–210)

Rocks are rotated boxes with per-kind squash (`stone_kinds.gd`, 6 kinds); wood
is square-tube beziers in 4 forms (`driftwood_form.gd`); iwagumi is one
hard-coded cluster recipe. These items are *generators* — mesh form, built on
018/019/010. **Dodge:** stone *palette*/aging and contact shading are
HOLISTIC #067–#072; wet specular is VISUAL_POLISH #96. Gate density behind
`form_detail` (013); `dev/footprint_probe.gd` after every item.

- [x] **176 [P1 L] Stones stop being boxes.** `stone_form.gd` (018) ships its first real output: clustered multi-box composites with half-voxel chipping (009) replacing the single rotated box per stone. Silhouettes gain concavity. Plan first.
- [x] **177 [P2 M] Dragon stone has holes.** `dragon` kind carves pits/holes: inset dark cells with brightened rims scattered by seed — the defining feature of the stone.
- [x] **178 [P2 M] Slate cleaves.** `slate` kind becomes thin stacked plates with slight overhangs (3–5 plates per stone, offset edges).
- [x] **179 [P2 M] River rounds are round.** `river` kind uses 010's superellipsoid meshes — smooth worn forms (gated by `form_detail`; boxes below tier 1).
- [x] **180 [P3 S] Lava is pitted.** `lava` kind gets dense small dark surface cells (high-frequency pitting) over the composite form.
- [x] **181 [P3 S] Sandstone is layered.** `sandstone` kind shows horizontal banding as stepped strata ledges, not just colour bands.
- [x] **182 [P3 S] Ridge veins.** `grey_ridge` kind raises diagonal vein lines (single-cell raised runs) across faces.
- [x] **183 [P3 S] Seiryu veins.** White calcite vein inlays (bright cells along fracture planes) as an option on grey/ridge kinds.
- [x] **184 [P2 M] Stones come in families.** Cluster generator: one parent boulder + 2–5 satellites of the same kind, shared orientation grain and strata direction — geology, not a yard sale.
- [x] **185 [P1 L] Generative iwagumi.** Replace the fixed `_build_iwagumi_clusters` (`world.gd:4855`) recipe with a placement solver: oyaishi at a thirds point, fukuishi/soeishi by size ratio, all strata parallel, flow-facing lean. Seed-deterministic. Plan first.
- [x] **186 [P2 S] Stones sit in the bed.** Every stone's base cells sink below the substrate line (clip or bury the bottom row) — nothing floats on the sand. Pairs with 174's skirts.
- [x] **187 [P2 M] Wood is octagonal.** Land 019 across all 4 driftwood forms; verify no silhouette regressions at the four inspect angles.
- [x] **188 [P2 S] Taper to the tip.** Limb radius tapers continuously along each bezier (thick base → fine tip), replacing the current stepped size lerp.
- [x] **189 [P2 M] Root wads.** `STUMP` form grows a radial root flare at its base, roots running into the substrate (joins 174/186).
- [x] **190 [P2 M] Spiderwood forks.** `SPIDER` form adds recursive 2-way tip splits (two generations of finer branches) — the signature spiderwood lattice.
- [x] **191 [P3 S] Bark ridges.** Lengthwise raised ridge lines (single-cell runs) along thick limbs.
- [x] **192 [P3 S] Knots.** Dark knot discs where a branch was shed, 1–2 per thick limb, seeded.
- [x] **193 [P3 M] The hollow log.** `LOG` variant with a bore hole through it (swim-through) — interior darkened, rim worn bright.
- [x] **194 [P2 M] Manzanita.** Fifth driftwood form: wide fan angles, smooth bark (no ridges), fine multi-tip ends. Named in `driftwood_form.gd` beside the existing four.
- [x] **195 [P3 S] Wood wears the waterline.** Tall emergent wood shows 162's wet-dry band at the surface line.
- [x] **196 [P3 S] Wood sits in the bed too.** Same base-burial rule as 186 for all wood forms.
- [x] **197 [P3 S] Arches have keystones.** Stone arches place a visible keystone contact (touching cells, slight mutual flattening) — no floating spans.
- [x] **198 [P2 M] Prop silhouette pass.** `aquascape_object_library.gd` (~15 props): round towers become octagonal, masts taper, arch undersides clear the footprint probe — one cleanup commit per 5 props.
- [x] **199 [P3 S] Ornaments chip.** Old ornaments (tank age) show edge-chipping cells (bright exposed material at corners).
- [x] **200 [P2 M] Slope-lit faces.** `voxel_mm.gdshader` derives a cheap top-lightening/side-darkening from each cell's position in the object's height field — fake form shading that makes composites read as one mass.
- [x] **201 [P2 S] Size classes per layout.** `boulder_field` and `live_rock` layouts draw from ≥3 stone size classes (anchor/mid/scatter) rather than near-uniform sizes.
- [x] **202 [P3 M] Composition report.** `dev/footprint_probe.gd` gains a report-only composition readout: midground mass %, largest-stone thirds offset, open-space ratio. Humans judge; nothing auto-moves.
- [x] **203 [P2 S] Pairing sets.** Curated wood+stone pairing table per biotope (jungle: spider+river; blackwater: log+none; iwagumi: ridge only…) consumed by `_build_hardscape` layout styles.
- [x] **204 [P2 M] Anchor sockets.** Wood forms expose predefined anchor cells where epiphytes snap (visual grip: moss/anubias sit *on* a socket, roots wrapping a half-voxel). §08's 297 consumes this.
- [x] **205 [P3 S] Flat tops flagged.** Stone generator marks flat top faces as metadata (shrimp idle spots; behaviour already picks surfaces — give it honest geometry to pick).
- [x] **206 [P2 M] Caves.** Stone overhang generator: two-stone lean-to with interior darkening term (077's corner AO reused) — a shadowed void that reads as *shelter*.
- [x] **207 [P1 S] Form budget guard.** All new generators respect a per-object face/instance budget table in `stone_form.gd`/`driftwood_form.gd`; `smoke_stone_forms.gd` (210) asserts it.
- [x] **208 [P2 S] One tank, one geology.** Stone family parameters (kind, vein direction, strata angle) derive from the tank seed so every stone in a tank agrees, unless the layout explicitly mixes.
- [x] **209 [P2 S] Potato keeps boxes.** `form_detail` 0 renders today's box hardscape untouched; verify identical captures at tier 0.
- [x] **210 [P1 S] Stone smoke.** `scripts/smoke_stone_forms.gd`: builds 6 kinds × 3 sizes × 2 seeds; footprint probe clean, budget (207) held, family coherence (208) asserted.

## §07 Fish form (211–260)

76 species: stacked cuboids with slab eyes, one-voxel mouths, a small shared
tail-template set, and juveniles that are uniformly scaled adults
(`FishGrowth.scale_for`: 0.22/0.45/0.80/1.0). Species *paint* shipped in
BEAUTY 06 — these items are **geometry templates and shader-space form**, in
`fish.gd` `_build_body` + `fauna_voxel_builder.gd` + `fauna_mm_common.gdshaderinc`.
**Hard rule:** no new moving voxels (`MOTION_BUDGET.md`); motion belongs to
`CREATURE_MOTION_700`. Static detail cells, half-voxel offsets (009), scale
changes on existing voxels, and shader tricks only.
Verify with `scripts/fish_portrait_roster.sh` batches; budget via
`smoke_fish_form.gd` (260).

- [x] **211 [P1 M] Eyes become eyes.** Replace the slab eye with a rounded cluster: 3×3 half-voxel arrangement with trimmed corners on the `EyeLeft/EyeRight` pivots (`fish.gd` ≈ 3141) — octahedral, not flat.
- [x] **212 [P2 S] Iris rings.** Per-species iris ring colour (gold/red/silver) between pupil and socket, from a new `eye_iris` genome field with family defaults.
- [x] **213 [P2 S] Pupils respond to light.** Shader-space pupil disc radius shrinks under high `iaq_beam` intensity (albedo trick in `fauna_mm_common` via an eye mask channel — nothing moves).
- [x] **214 [P2 S] Catchlight knows the key.** The eye highlight cell sits on the key-light side (sample beam direction at build/update), not a fixed offset.
- [x] **215 [P2 S] Wet eyes.** Fresnel gloss term applied only to eye cells (eye mask in `INSTANCE_CUSTOM` spare bits) — the dead-eye problem is mostly missing gloss.
- [x] **216 [P3 S] Lips.** Terminal mouths get one half-voxel lighter lip rim above the mouth cell.
- [x] **217 [P2 M] Suckers suck.** Plecos/otos get an oval sucker-disc under the head, visible when glass-hanging (the behaviour exists; the mouth doesn't).
- [x] **218 [P2 S] Barbels come from somewhere.** Barbel chains root in defined pits (dark half-cells): cory 3 pairs, loach 4 pairs — counts per species in the genome, audited against 020's spec.
- [x] **219 [P2 S] Gill slit.** Dark crescent line of cells behind the operculum — the single most load-bearing "fish anatomy" line we lack.
- [x] **220 [P3 S] Breathing cheeks.** Subtle rhythmic brightness on the operculum cells (shader phase per fish id; amplitude tiny; respects reduced motion).
- [x] **221 [P2 M] Nuchal humps.** Mature male cichlids grow a forehead volume (static cells added at adult + condition gates).
- [x] **222 [P3 S] Keels.** Compressed-body species get a ventral keel edge row — the knife-edge belly that makes an angel read side-on.
- [x] **223 [P2 S] Adipose fins.** Characins and corys get their missing tiny adipose fin nub (static, one cell).
- [x] **224 [P1 M] Four more tails.** `tail_shape` 6–9: deep-fork lyre, pintail, spade, double-sword — assigned across the shelf so the caudal silhouette stops repeating every third species.
- [x] **225 [P2 S] Sailfins.** Tall dorsal ray-fan template for sailfin molly (and any shelf species flagged), distinct from the generic dorsal.
- [x] **226 [P2 M] Fin rays.** Shader-space ray stripes along fin voxel runs (UV-aligned darkening in `fauna_mm_common`) — fins stop being flat flags at macro distance.
- [x] **227 [P2 S] Crowntail.** Betta crowntail morph: alternating ray-gap silhouette via alpha notches on fin edge cells.
- [x] **228 [P3 S] Veil depth.** Veil-tail morphs run two offset chain layers so the tail has thickness in three-quarter views.
- [x] **229 [P2 S] Membranes fade out.** `fin_translucency` ramps with distance from fin base (more transparent toward trailing edge) instead of one uniform value.
- [x] **230 [P3 S] Gourami feelers.** Pelvic fins on gouramis are single long feeler chains, not fin fans (soft chains exist; the assignment doesn't).
- [x] **231 [P1 M] Round the hull.** Half-voxel stepped offsets (009) along dorsal and ventral profile rows on the core body plans — the staircase silhouette is the #1 "voxel toy" tell at portrait distance.
- [x] **232 [P2 S] Snouts.** Nose-cell offset templates: upturned (hatchet), pointed (pencilfish), blunt (puffer) — three reusable snout profiles keyed from the genome.
- [x] **233 [P3 S] Hatchet keel.** Deep-chest keel template for hatchetfish (the species *is* that silhouette).
- [x] **234 [P3 S] The schnauzenorgan.** Elephantnose gets its curved chin extension as a static chain.
- [x] **235 [P2 M] Glass catfish are glass.** Body on `voxel_translucent.gdshader` with visible spine + organ-sac cells inside — a species the engine is uniquely equipped to do justice.
- [x] **236 [P1 M] Juveniles are not small adults.** `FishGrowth` gains per-stage proportion factors (head_frac, eye_frac, body_depth) consumed by `_build_body`: fry get big eyes, short snouts, thin bodies.
- [x] **237 [P2 S] Yolk-sac stage.** Newborn stage (scale 0.22) renders as 2–3 cells + visible yolk-sac bulge before the fry proportions kick in.
- [x] **238 [P2 M] Gravid truth.** Livebearer females: belly arc grows across pregnancy (scale on existing belly voxels) + dark gravid spot cells near the vent.
- [x] **239 [P2 S] Female depth.** Dimorphic species give females a deeper belly line (not just smaller fins) via a body_depth dimorphism factor.
- [x] **240 [P3 S] Old fish.** Elders get a slight spine sag (static rebuild at age threshold) + fin-edge fray notches.
- [x] **241 [P3 S] Lateral line.** Faint darker cell row along the flank with pore dots visible at macro radius.
- [x] **242 [P2 M] Scales at close range.** Distance-gated scale-lattice shimmer in `fauna_mm_common` (UV-space diamond grid modulating specular) — appears inside macro radius only.
- [x] **243 [P2 S] Mucous sheen.** Soft fresnel band over the body, slightly stronger on healthy fish (hook `health_grade.gdshaderinc`).
- [x] **244 [P2 S] Counter-shading audit.** Table-check all 76 species for dorsal-darker/ventral-lighter ramps; fix violators (a handful of shelf species are flat-shaded).
- [x] **245 [P2 S] Open mouths have insides.** The jaw pivot's open pose reveals a dark mouth-interior cell — feeding strikes currently open onto nothing.
- [x] **246 [P3 S] Teeth where due.** Predator species get a bright tooth-row hint inside the open mouth; pea puffer gets its beak plate.
- [x] **247 [P3 S] Nostrils.** Two tiny dark cells above the lip. Absurdly cheap; faces stop being blank.
- [x] **248 [P2 M] Eye-placement audit.** Eye height + snout distance per family checked against 020's spec table; fix the worst offenders (several shelf species have centered cyclops eyes).
- [x] **249 [P3 S] Shoulders.** Pectoral fin roots get a shoulder bump cell — fins currently glue onto flat flanks.
- [x] **250 [P2 S] The wrist.** Caudal peduncle narrows before the tail on fusiform species (half-voxel pinch) — the taper that makes a fish look fast.
- [x] **251 [P3 S] Betta pelvics.** Long paired ventral streamer chains on bettas (currently underscaled).
- [x] **252 [P3 S] Cory armor.** Two staggered scute-row shading lines along the flank (shader-space, pairs with 226).
- [x] **253 [P3 S] Pleco ridges.** Raised dorsal ridge row cells + the omega-iris eye paint plecos are known for.
- [x] **254 [P3 M] Puffers puff.** Threat response swaps to an inflated body template (scale on existing voxels, like pregnancy — no new moving parts), rare and brief.
- [x] **255 [P3 S] Bottom-huggers flatten.** Flattened disc body template for hillstream-type shelf species (wide pectoral skirt, low profile).
- [x] **256 [P2 S] Angels are tall.** Angelfish ratio audit (height ≥ 1.4× length at adult) + 3-link pelvic streamer chains.
- [x] **257 [P3 S] Swords.** Swordtail males get the lower-caudal sword extension template.
- [x] **258 [P3 S] Shark profiles.** Rainbow/red-tail shark species get the high triangular dorsal template.
- [x] **259 [P1 L] Silhouette dedupe.** Instrument like `smoke_species_identity.gd` but for *shape*: pairwise silhouette distance across all 76; report the 10 most-confusable pairs; fix via 224/232/255 templates. Plan first.
- [x] **260 [P1 S] Fish form smoke.** `scripts/smoke_fish_form.gd`: builds all 76 species; asserts eye/mouth/gill/fin part presence per genome, voxel budget unchanged vs a recorded baseline, and 236's stage proportions apply.

## §08 Plant architecture (261–300)

58 catalog species share ~15 leaf templates (`leaf_shapes.gd`); mosses fall back
to column/needle; carpets have no visible runners; many juvenile-form fields sit
empty. These items are **static form constructors** in `plant.gd` /
`leaf_shapes.gd` / `plant_skeleton.gd`. **Dodge:** growth-over-time, melt
*logic*, deficiency colour — all PLANT_NATURALISM / HOLISTIC §8. If an item
needs a lifecycle hook, consume the existing one; never add one.

- [x] **261 [P1 M] Sword blades.** Lance leaves for swords get a midrib ridge row + arched droop profile (bend the stamp, not the sim) — the Amazon sword silhouette.
- [x] **262 [P2 S] Crypt ruffles.** Alternating half-voxel edge offsets along crypt leaf margins — the wavy edge that says Cryptocoryne.
- [x] **263 [P2 S] Vallisneria twists.** Ribbon template gets a gentle quarter-twist down its length + tip taper.
- [x] **264 [P2 M] Java fern truthfully.** Bifurcated leaf tips, black rhizome body cells, and plantlets budding on old leaves (static buds; the shed is lifecycle's job).
- [x] **265 [P2 M] Anubias truthfully.** Thick petiole cells, visible creeping rhizome, refined heart-leaf stamp — the hardiest plant in the hobby deserves its own build.
- [x] **266 [P3 S] Bucephalandra.** Compact wavy small-leaf template + white fleck cells.
- [x] **267 [P2 M] Phyllotaxis at the nodes.** Stem species get a per-species node arrangement constant (opposite / alternate / whorled) used when placing leaf whorls — stems stop being bottle brushes.
- [x] **268 [P3 S] Apex clusters.** Rotala-type stems pack leaves denser at the growing tip than at lower nodes.
- [x] **269 [P3 S] Two-faced leaves.** Ludwigia-type species get distinct top/underside tint pairs (the red underside flash when flow lifts a leaf).
- [x] **270 [P3 S] Serration.** Edge-notch cells on large stem leaves (hygrophila and kin).
- [x] **271 [P1 L] Mosses get architecture.** Three distinct moss constructors replacing the column/needle fallback: christmas (triangular fronds), weeping (downward arcs), flame (upward twists). Plan first; this is the most-used epiphyte class in the game.
- [x] **272 [P3 S] Growth fronts.** Moss shows bright new-tip cells at frond ends only (consumes the existing growth state, paints the tip).
- [x] **273 [P2 M] Runners.** Carpet species (monte carlo, glosso) connect crowns with visible stolon stems — the lattice that makes a carpet read as one organism.
- [x] **274 [P3 S] Glosso lies flat.** Glossostigma leaf pairs sit horizontal along the ground, not upright.
- [x] **275 [P2 S] Hairgrass arcs.** Fine needle template with tip bend + clump fan spread (currently straight pins).
- [x] **276 [P3 S] Sag fans.** Dwarf sagittaria: recurved blade fans + runner spacing.
- [x] **277 [P3 S] Crinum.** Tall spiral-ribbon template (the twist is the species).
- [x] **278 [P2 S] Petioles taper.** Leaf stalks thinner than blade attachments everywhere (half-voxel stalk cells) — crowns currently meet leaves at equal thickness.
- [x] **279 [P2 M] Golden-angle crowns.** Rosette constructors place leaves at the golden angle (137.5°) by age order — fixes the fan-clumping at high leaf counts on crypts/swords.
- [x] **280 [P2 M] Fill the juvenile forms.** The species with empty juvenile/heterophylly fields in `real_species_library.gd` get real juvenile templates (at minimum: hygro, sword, crypt, val).
- [x] **281 [P2 M] Emersed tips.** Stems crossing the waterline switch to an emersed leaf form above it (smaller, waxier tint) — pairs with 162/195's wet-dry language.
- [x] **282 [P2 M] Lily pads.** Round pad with the radial notch, surface-snapped flat pose, red underside — floats *on* the surface field (001), tilting with it.
- [x] **283 [P3 S] Lotus.** Red-brown arrow pads holding mid-column (the tiger lotus look).
- [x] **284 [P2 S] Frogbit above, beard below.** Round pads with radial vein paint + dangling root beards wired to `floater_roots.gdshader`.
- [x] **285 [P3 S] Salvinia pairs.** Paired oval leaves with hair-row bright picks.
- [x] **286 [P3 S] Lettuce funnels.** Water lettuce rosette funnels with ribbed leaves.
- [x] **287 [P2 S] Duckweed clumps.** Duckweed mats cluster into drifting colonies (clump seeds in `floating_plant.gd` placement) — the uniform speck grid is the tell.
- [x] **288 [P3 S] Riccia tufts.** Bright mat tufts flagged as heavy pearlers (the pearling pool already exists; give it the right host).
- [x] **289 [P3 S] Node roots.** Mature stems grow aerial root nubs at their lower nodes (static cells).
- [x] **290 [P3 S] Holes before the fall.** Senescent leaves get hole cells before shedding (`foliage_senescent_mm.gdshader` already fades; geometry should decay too).
- [x] **291 [P2 M] Melt is visible.** Crypt-melt leaves collapse visibly (droop pose + translucency ramp) before removal — consume the existing melt state, add the form.
- [x] **292 [P3 S] Cut planes.** A trimmed stem shows a flat cut top cell (brighter interior) — the regrowth is lifecycle's; the cut is ours.
- [x] **293 [P2 M] Veins.** Midrib + primary vein darkening along the template axis in `foliage.gdshader`/`foliage_mm.gdshader` (UV-space, per-template axis uniform).
- [x] **294 [P3 S] Underside ribs.** Single-voxel midrib ridge on the underside of large leaves (visible when flow flips a leaf).
- [x] **295 [P3 S] Bolbitis.** Dark craggy pinnate template distinct from java fern.
- [x] **296 [P2 M] True pinnate.** Pinnate constructor with real leaflet pairs along a rachis (watersprite, bolbitis share it).
- [x] **297 [P2 M] Moss grips the wood.** Epiphyte placement consumes 204's anchor sockets: pads conform to the anchor curvature, roots wrap a half-voxel — no more floating moss pads.
- [x] **298 [P3 S] Plantlet drift.** Fern plantlets occasionally detach and lodge downstream (slow, rare; the one §08 item with motion — reduced-motion gated and flow-driven).
- [x] **299 [P1 M] Constructor coverage.** Map all 58 catalog IDs → constructor; publish the table in the ledger; fix the 8 worst still-generic species.
- [x] **300 [P1 S] Plant form smoke.** `scripts/smoke_plant_form.gd`: builds the catalog; asserts per-family constructor assignment (299's table) + instance budgets.

## §09 Small life (301–325)

Shrimp are opaque box chains, snail whorls are coarse stacks, microfauna is
three near-identical specks, and fry are scaled adults (fixed in 236/237).
Inverts carry disproportionate "it's alive" weight at macro distance.

- [x] **301 [P2 M] Carapace layer.** Shrimp get a translucent outer shell layer: half-voxel offset shell cells over the body (`shrimp.gd` `_build_body`) — the glassy look of a real caridina.
- [x] **302 [P2 S] Compound eyes.** Shrimp eye domes: rounded dark clusters with gloss (215's eye-gloss term reused), on stalks where the plan says.
- [x] **303 [P2 M] Berried females.** Egg-cluster cells under the tail, with a faint shader-phase shimmer standing in for pleopod fanning (no moving voxels).
- [x] **304 [P3 S] Saddles.** Female shrimp show the ovary saddle through the carapace (bright cells under 301's shell layer).
- [x] **305 [P2 M] Molts.** Molting leaves a ghost-white translucent molt prop on the substrate that decays over days — the thing every shrimpkeeper photographs.
- [x] **306 [P3 S] Rostrum + reach.** Rostrum spike cell and antennae scaled to body per species.
- [x] **307 [P2 M] Finer whorls.** `snail_shell.gd` tower/turbo spirals at 2× whorl resolution (half-voxel steps) — the coarse stack is the giveaway at macro.
- [x] **308 [P3 S] Ramshorn truth.** Planispiral correctness + translucent young shells with the red body visible through.
- [x] **309 [P3 S] Nerite patterns.** Stripe/dot pattern templates on the shell UV (2–3 sets).
- [x] **310 [P3 S] Apple snail siphon.** Extended siphon cell visible during surface trips.
- [x] **311 [P3 S] Foot ruffle.** Mystery snail foot gets a ruffled edge row where it meets the glass.
- [x] **312 [P3 S] Limpet domes.** Flattened cone silhouette on glass (distinct from turbo stacks).
- [x] **313 [P3 S] Operculum.** Retracted snails show the operculum disc sealing the aperture.
- [x] **314 [P2 M] Clams that gape.** Growth-ring ridge lines on the shells + open-filtering vs snapped-shut poses (`clam.gd` has the hinge; give it states).
- [x] **315 [P3 S] Byssus.** Thread cells anchoring the clam to substrate.
- [x] **316 [P3 S] Parapodia.** Bristle worms get bristle pick cells per segment + a tapered tail segment (`bristle_worm.gd`'s 5 equal segments).
- [x] **317 [P2 M] Six microfauna.** `microfauna_swarm.gd` 3 → 6 morphs: copepod (teardrop + antennae), ostracod (bean), daphnia (round + dark eye spot) join the existing three, at the same 0.020–0.038 scales.
- [x] **318 [P3 S] Seed shrimp scurry.** Flat-oval bottom morph assigned to the substrate-dwelling share of the swarm.
- [x] **319 [P3 M] Hydra tentacles.** 4–6 fine chains from the column tip (slow sway; reduced-motion aware; the one §09 motion item).
- [x] **320 [P3 S] Planaria.** Flat arrow-head glider on glass (rare pest visual, scenario-gated).
- [x] **321 [P3 S] Scuds.** Side-swimming comma form for amphipod scenarios.
- [x] **322 [P2 S] Egg clutches.** Nerite white dots on wood/glass; mystery-snail pink clutch above the waterline — static props from the existing breeding hooks.
- [x] **323 [P3 S] Fry glint.** Fry (236/237 proportions) get a single glint cell — the flash that betrays a fry cloud in a real tank.
- [x] **324 [P3 S] Ghost shrimp.** Translucent-body variant on `voxel_translucent.gdshader` with a visible gut line (235's idiom).
- [x] **325 [P1 S] Invert form smoke.** `scripts/smoke_invert_form.gd`: builds shrimp/snail/clam/worm/microfauna variants; part presence + budgets.

## §10 Particles & debris (326–355)

Food is boxes at different sizes; waste is cubes; bubbles are soft spheres.
Debris is where the eye checks whether a tank is *lived in*.
**Dodge:** dust-mote colour/density editorial (VISUAL_POLISH #136–140), particle
*budgets* (BEAUTY 0858–0900). Every motion item respects reduced motion.

- [x] **326 [P1 M] Flakes are flat.** Flake food becomes flat irregular quads that flutter-descend (rock side to side), darken as they soak, then sink faster (`waste_particle.gd` FOOD subtype flake).
- [x] **327 [P2 S] Pellets bounce once.** Pellet subtype: round form, single small bounce on substrate contact.
- [x] **328 [P2 M] Wafers get rasped.** Wafer subtype sinks flat; when shrimp/pleco feed on it, it shrinks from the rim inward (radius decay, not uniform scale).
- [x] **329 [P2 M] Bloodworms.** Worm treat subtype: short red 3-segment chains with a slow wriggle (chain phase, not new bones).
- [x] **330 [P3 S] Stringy waste.** Fish occasionally trail a 2–3 segment waste string briefly (rare, tasteful, reduced-motion gated).
- [x] **331 [P3 S] Shrimp pellets.** Shrimp waste kind renders as tiny cylinders, not cubes.
- [x] **332 [P2 M] Floc.** Bacterial-bloom events spawn soft translucent clumps that shear apart in flow (3–5 cell clusters sampling `iaq_flow_tex`).
- [x] **333 [P2 S] Floor drift.** Near-floor detritus tumbles slowly along the bed (distinct layer from midwater snow), settling into 143's berm corners.
- [x] **334 [P2 S] Bubbles wobble by size.** `bubble.gdshader` vertex deform scaled by radius — big bubbles wobble, small ones stay spherical.
- [x] **335 [P3 S] Bubbles merge.** Two touching surface bubbles combine with a brief film bulge (038's raft system).
- [x] **336 [P3 S] Pop rings.** A popping raft bubble leaves a ring (030) + a 1-frame droplet speck.
- [x] **337 [P2 S] Pearling releases.** Leaf pearling bubbles grow in place, then detach on flow gusts (the pooled particles get a hold-then-release phase; pairs 055).
- [x] **338 [P2 M] CO2 mist.** Diffuser prop emits a micro-bubble stream that visibly dissolves mid-column (shrinking particles), for high-tech scenarios (pairs 376).
- [x] **339 [P2 S] Mixed bubble spectrum.** Airstone emits a size mix (fine + occasional coarse), not uniform spheres.
- [x] **340 [P3 S] Crumb clouds.** A feeding strike on a pellet breaks off 2–3 crumb specks that nearby fish chase — the frenzy multiplier.
- [x] **341 [P2 S] Near motes are bigger.** Mote size + glint scale with camera distance band (parallax depth cue in `mote.gdshader`).
- [x] **342 [P2 S] Dirty filter, dirty water.** Suspended mote density follows filter maintenance state — the water itself reports neglect.
- [x] **343 [P3 S] Eddy orbits.** Motes behind hardscape orbit briefly in the wake (sample flow curl) — the tell-tale eddy behind every real rock.
- [x] **344 [P3 S] Grazing dots.** Snail paths leave faint dotted waste trails on glass film (clears with the film).
- [x] **345 [P3 S] Leaf fragments.** Shed senescent leaves (290) break into 2–3 drifting fragments that settle as litter.
- [x] **346 [P3 S] Tannin wisps.** New wood emits faint dark tendril wisps for its first days (shader tendrils near the wood, not pigment).
- [x] **347 [P2 S] Dig clouds.** Digging fish kick a sand puff that drifts with flow and settles (puff density by substrate profile).
- [x] **348 [P3 S] Mold whiskers.** Uneaten food older than a day grows white whisker cells before it converts to waste — neglect made visible.
- [x] **349 [P3 S] The pour.** Water-change refill disturbs a visible swirl + bubble burst at the pour point (048's companion).
- [x] **350 [P3 S] Net wake.** Care-action sweeps stir a brief particle wake along the tool path.
- [x] **351 [P2 S] Film specks ride.** Surface dust specks slide toward the outflow along surface velocity (033's mask drives them).
- [x] **352 [P2 S] One glint budget.** Consolidate 054/091/162/323 glints under one budget constant + the 059 probe — sparkle is a spice, meter it.
- [x] **353 [P1 M] Debris LOD.** Beyond a radius, waste chips merge into batch imposters (`WasteParticleBatch` already exists — extend with a far tier) so §10's additions stay free.
- [x] **354 [P1 S] Reduced-motion ledger.** One table in the ledger listing every §02/§09/§10 motion item and its gate; `AccessibilityRuntime` audit confirms each.
- [x] **355 [P1 S] Debris smoke.** `scripts/smoke_debris_forms.gd`: spawns each food/waste kind; asserts mesh kind per subtype, LOD switch (353), and budget caps.

## §11 The room behind the glass (356–380)

The room sells the photo: a tank in a *place*. Current furniture is a short
fixed prop set; the backdrop is flat; the stand is plain boxes.
**Dodge:** clock/lava-lamp props and tank→room glow are open in BEAUTY 05;
room *value ladder* is HOLISTIC. These items are aquarist equipment + structure.

- [x] **356 [P2 M] Backdrop with a body.** Rear photo-backdrop becomes a dimensional sheet: slight curl at the edges, clip props at the rim, a hair of parallax from the rear glass (`_build_tank_backdrop`, `world.gd:5086`).
- [x] **357 [P3 S] Blackout vinyl.** Matte black backdrop option with a faint vinyl sheen at grazing angles.
- [x] **358 [P3 S] Frosted film.** Frosted backdrop option that diffuses the room's window light into a soft gradient.
- [x] **359 [P2 M] Cabinet joinery.** Stand cabinet gets door seams, hinges, handles, and a kickboard (`_build_tank_stand`, `world.gd:12887`) — boxes become furniture.
- [x] **360 [P2 S] Stands match tanks.** Stand style per vessel class: metal frame for big braced tanks, cabinet for mid, desk for nano (one table beside `VESSEL_PRESETS`).
- [x] **361 [P3 M] The door ajar.** One cabinet door can sit ajar revealing a dark interior with filter-canister + bottle silhouettes.
- [x] **362 [P2 M] Keeper clutter.** Three-prop set: net hanging on the tank side, bucket by the stand, folded towel on the rim corner — per environment-preset flags.
- [x] **363 [P3 S] CO2 hardware.** Cylinder + regulator prop beside the stand on high-tech scenarios (338's source).
- [x] **364 [P3 S] Dosing row.** Small bottle row on the stand top (count by scenario tech level).
- [x] **365 [P3 S] Test kit.** Box + vial props (one vial tinted — a wink at the chemistry sim).
- [x] **366 [P3 S] The wall socket.** Power strip + timer on the wall; cable drops from fixture/filter/heater converge there (120/117/118's terminus).
- [x] **367 [P2 S] Wall scallop.** The fixture throws an upward light scallop on the wall above the tank (analytic gradient on the wall quad) — every real tank wall has it.
- [x] **368 [P2 M] Window parallax.** Window frame and the outside plane sit at different depths so camera orbit shifts them slightly (two quads, not one).
- [x] **369 [P3 S] A rug.** Rug-under-stand option per environment preset (one flat quad, pattern from palette).
- [x] **370 [P3 S] Skirting.** Skirting-board line at the wall/floor junction across presets — rooms stop being abstract planes.
- [x] **371 [P3 S] The print.** A small framed fish print on the wall of one preset (quiet nod; palette-safe).
- [x] **372 [P3 S] The shelf.** Wall shelf with spare jars/food tins above the tank for the den presets.
- [x] **373 [P2 S] Standby LEDs.** At night, tiny emissive pin lights: filter status, heater pilot (374), power strip — the constellation of a fishroom after dark.
- [x] **374 [P3 S] Heater pilot.** In-tank heater shows its red/green pilot dot tied to actual heating state.
- [x] **375 [P2 M] Filtration is visible.** Intake/outflow props match the filtration setting: sponge (stone + lift tube), HOB (116), canister (intake strainer + spray bar or lily pipes).
- [x] **376 [P3 M] Lily pipes.** Clear glass inflow/outflow curves for high-tech scenarios (010's generator; glass shader).
- [x] **377 [P3 S] Room dust.** Dust motes in the window shaft only (room-side mote layer, separate budget from tank motes).
- [x] **378 [P3 S] Somewhere to sit.** Chair/stool silhouette by the desk presets — a keeper lives here.
- [x] **379 [P3 S] Curtains breathe.** Window curtain edge with a very slow sway (reduced-motion: static).
- [x] **380 [P1 S] Room prop smoke.** `scripts/smoke_room_props.gd`: builds all 11 `ENVIRONMENT_PRESETS`; prop counts per preset flag table, footprint sanity, no tank-palette contamination.

## §12 Camera & display (381–410)

This section deliberately owns the two directions `VISUAL_DIRECTIONS_20.md`
left unattempted (#9 silhouette budget, #10 world-vs-HUD resolution) and closes
the partial #8 (default framing too wide). **Dodge:** follow-camera polish,
zoom-easing and framing *sheets* are open in BEAUTY 1610–1700; camera perch/tour
are HOLISTIC #026–#039.

- [x] **381 [P1 M] Run the silhouette probe.** Execute 007 across all 76 species at default framing; publish the table in the ledger. This is VD #9 getting an owner.
- [x] **382 [P1 M] Act on the worst five.** For the five species under the minimum readable height: nudge camera default radius (386), species `adult_voxel_scale` floor, or both — design-reviewed against 020's spec, one commit per species.
- [x] **383 [P1 L] Pixel-snap the HUD.** VD #10: in the pixel look, HUD font sizes and panel positions quantize to integer multiples of the internal pixel (world 1024×576 vs window 1536×864 = 1.5× mismatch today). `PanelTheme.scaled_size` gains a snap mode. Plan first — this is the doc's largest display change.
- [x] **384 [P2 S] Macro form preset.** Camera preset in `camera_views_panel.gd`: FOV 30°, radius 2.2, for form review (ships to players as "Macro").
- [x] **385 [P2 S] Ortho elevation.** True orthographic front-elevation toggle in the same panel — how aquascapers actually judge a layout.
- [x] **386 [P1 M] Default framing per scenario.** Apply 012's `hero_cam` table as each scenario's starting camera — closes VD #8's "close-up default still wide". Review the full roster in §14 (483).
- [x] **387 [P2 S] Steady hands at macro.** Handheld drift amplitude in `camera_controller.gd` scales inversely with zoom — macro shots go near-tripod.
- [x] **388 [P2 M] Never clip the glass.** Camera entering a pane fades that pane's `face_veil` instead of clipping through geometry (one near-plane check + glass uniform).
- [x] **389 [P3 S] Photo grids.** `pixel_grid.gdshader` gains thirds + golden-ratio overlay modes for photo mode.
- [x] **390 [P3 S] Crop guides.** Photo-mode aspect masks: 4:5, 1:1, 16:9 (letterbox preview before export).
- [x] **391 [P3 S] Cinema bars.** Optional 2.35:1 bars as a photo-mode toggle (bars take the room-wall value from 393, not pure black).
- [x] **392 [P1 S] Filter per look.** Display blit filtering becomes a `RenderLook` flag: nearest for pixel, linear for the painterly looks — watercolor currently upscales with pixel-crisp edges on some paths.
- [x] **393 [P2 S] Letterbox is a wall.** Integer-upscale letterbox bars take the room-wall value (`Color(0.04,0.05,0.06)` today) so the frame continues the room instead of amputating it.
- [x] **394 [P2 S] Sharp only when integer.** `display_sharp` auto-mode engages only when the upscale is an integer ≥2× (`RenderResolutionAudit` exposes the factor).
- [x] **395 [P3 S] Gentle fullscreen.** Fullscreen/windowed toggle crossfades 0.2 s instead of snapping (reduced motion: instant).
- [x] **396 [P2 S] DPI floor.** `PanelTheme` clamps effective font pixel size on small hiDPI windows so captions never fall under ~9 physical px.
- [x] **397 [P3 S] Multi-view seams.** Multi-view layout gets equal gutters + a themed divider line (token from §13) — currently raw viewport edges.
- [x] **398 [P2 M] No half-built first frame.** Hold the display black (or on the menu) until the World's ~200-frame build settles — boot currently flashes an empty tank before plants arrive.
- [x] **399 [P3 S] Paused looks paused.** Subtle desaturation grade while the sim is paused (distinct from photo mode's grade), reduced-motion safe.
- [x] **400 [P2 M] Honest exports.** Photo export writes PNG at 2× internal resolution with a caption strip (scenario, day, look) via the existing photo path.
- [x] **401 [P2 M] Cards show your tank.** `tank_menu.tscn` slot cards use a real saved snapshot thumbnail (captured on save) with `tank_preview.gdshader` as the fallback for never-opened slots.
- [x] **402 [P1 S] Resize smoke.** `scripts/smoke_hud_resize.gd`: HUD regions (`hud_layout.gd`) non-overlapping and on-screen at 1024×640, 1366×768, 1920×1080, 3440×1440.
- [x] **403 [P3 S] Ultra-wide caps.** Beyond ~21:9, cap world FOV widening and offer room-value side bars (393's idiom) instead of stretching the tank.
- [x] **404 [P3 S] Portrait floor.** Minimum supported aspect guard: below it, HUD regions stack vertically rather than colliding (mobile portrait path already half-exists in `MobileHUD`).
- [x] **405 [P2 S] Finish combos matrix.** `RenderLook` gains an allowed-finish matrix: CRT + painterly combinations that fight each other are blocked (e.g. crt over watercolor finish).
- [x] **406 [P2 S] Home means home.** Double-tap/Home key eases the camera to the scenario hero framing (386) over 0.6 s (reduced motion: cut).
- [x] **407 [P3 S] Idle reveal.** After 60 s of no input with no panel open, HUD chrome fades to near-zero and the frame becomes the screenshot; any input restores. (The screensaver *tour* is HOLISTIC #039 — this is only the chrome fade.)
- [x] **408 [P3 S] Focus pulls, not snaps.** Follow-mode DOF parameter changes ease over 0.4 s (`main._update_follow_dof`) — grep BEAUTY 16xx first; if its follow-DOF item covers easing, tick there.
- [x] **409 [P1 M] Panel capture harness.** Extend `dev/ui_capture.tscn` to open and capture every panel/modal state — the §13 review instrument.
- [x] **410 [P1 S] Display mode smoke.** `scripts/smoke_display_modes.gd`: cycles all 11 looks × display modes; asserts the filter flag (392), letterbox value (393), sharp gating (394), and the combo matrix (405).

## §13 UI: the token law (411–470)

`PanelTheme` has a real system (SPACE_1..6 = 4/8/12/16/24/32; CORNER 4/10/12;
a 7-step type scale) — and the panels around it freelance: radius 6 and 8
hardcodes, raw `Color(0.…)` literals, raw font sizes 10/11/12 that skip
`scaled_size`, emoji icons over an orphaned drawn-icon system, empty focus
styleboxes. This section is the enforcement pass plus the missing surfaces.
**Dodge:** chip/rail *editorial* content (VISUAL_POLISH #168–185) and BEAUTY's
token *sketches* (1701–1800 — if one names the same control, implement once,
tick both). Verify via 409's capture harness + 005's smoke.

- [x] **411 [P1 M] The theme resource tells the truth.** Generator script populates `assets/theme/walstad_theme.tres` (today: font-only) from `PanelTheme` tokens — StyleBoxes, colors, font sizes — so any new Control inherits the system by default.
- [x] **412 [P2 S] Token sweep: notifications.** `notifications_panel.gd`: card radius 8 → tokens, margins 10/8 → SPACE_*, local `Color(0.10,0.12,0.18,0.78)` → theme roles.
- [x] **413 [P2 S] Token sweep: adopt.** `adopt_panel.gd`: card radius 6, CTA radius 4 → tokens; fonts 12/11 → `scaled_size`.
- [x] **414 [P2 S] Token sweep: library.** `library_panel.gd`: plate radius 8, fonts 10/11/12, `Color(0.04…)` locals → tokens.
- [x] **415 [P2 S] Token sweep: HUD cluster.** `main.tscn` cluster radius 10/6 mix + rail styleboxes 8 → `PanelTheme` constants (via 411's resource where possible).
- [x] **416 [P3 S] Token sweep: tooltips.** Tooltip stylebox (radius 4, `Color(0.07,0.08,0.13,0.96)`, 0.3 s delay) → CORNER_CHIP + BG tokens + one delay constant.
- [x] **417 [P2 S] Token sweep: tank menu.** `tank_menu.gd` thumb/status/delete-hover colors → roles that track paper/high-contrast modes.
- [x] **418 [P2 M] Adopt joins the house.** Restyle the arcade-cyan adopt cards to house chrome (keep the warmth; lose the IAP-shop glow) + proper hover/pressed states.
- [x] **419 [P2 S] Token sweep: residents.** `residents_panel.gd` incl. the hardcoded `Color8(255,215,80)` "Now following" gold → an accent role.
- [x] **420 [P2 S] Spacing sweep A.** Notifications/adopt/library content margins and separations (observed 6/7/10/14 strays) → nearest SPACE_*.
- [x] **421 [P2 S] Spacing sweep B.** Residents/mind/chronicle/camera panels — same normalization.
- [x] **422 [P2 M] Chrome via one builder.** Migrate the panels above onto `PanelTheme.panel_card()` (015) so chrome drift cannot recur.
- [x] **423 [P2 S] Meta audit.** Every themed Control carries `fg_role`/`panel_chrome` meta so paper/high-contrast restyles catch it; add the check to 005's smoke.
- [x] **424 [P1 S] Flip the gate.** With 412–423 landed, 005's token smoke graduates from report to failing gate in `run_smokes.sh`.
- [x] **425 [P1 M] Bake the nav icons.** Run 006; `assets/ui/nav/` gains the 12×12 PNG set (nearest import). The empty directory has shipped in every build since v0.2.40.
- [x] **426 [P1 M] Rail goes drawn.** `UiIcons.apply_rail_button` routes through the baked `UiNavIcons` set; retire the ASCII `≡ ▦ ♪ ⚙` glyphs.
- [x] **427 [P2 M] Retire the emoji toggles.** 🧠 📖 📷 👥 (Mind/Chronicle/Camera/Residents) get drawn 12×12 glyphs added to the pattern set, same stroke rules.
- [x] **428 [P2 S] No emoji flash.** Clear the emoji defaults baked into `main.tscn` buttons so pre-runtime frames never show them.
- [x] **429 [P3 S] Ecosystem micro-icons.** Library ecosystem tab's emoji → drawn micro-icons (8×8, same family).
- [x] **430 [P2 S] Icon law in the style guide.** STYLE_GUIDE block: 12×12 grid, stroke weight, corner rules, the no-emoji rule — so the next icon matches without archaeology.
- [x] **431 [P3 S] Chip glyphs.** Status chips swap emoji/unicode dots for 8×8 drawn glyphs where used (content/editorial stays VISUAL_POLISH's).
- [x] **432 [P1 M] An achievements panel.** `Milestones.rows()` is UI-ready with no UI: list panel with earned/unearned states + dates, reached from the rail or settings. The game has 250+ shipped systems and no trophy room.
- [x] **433 [P3 S] Toast → trophy.** Milestone toasts deep-link to 432's panel.
- [x] **434 [P2 S] Colorblind lives in Accessibility.** Move (or mirror) the protan/deutan/tritan selector from Render → "Pixel-art polish" into Settings → Accessibility, with a link chip back.
- [x] **435 [P2 M] Search all settings.** Mount `SettingsSearch` (exists only in `render_panel.gd`) across all seven settings tabs.
- [x] **436 [P3 S] Sections remember.** Settings fold-sections persist open/closed state per user.
- [x] **437 [P3 S] Tab economy.** Settings tab icons + shorter localization-safe labels ("Accessibility" overflows at 1.3× string growth today).
- [x] **438 [P2 S] Danger reads as danger.** Advanced-tab destructive actions get the danger tokens + a confirm step (currently styled like any button).
- [x] **439 [P1 M] Focus you can see.** Fill `main.tscn`'s empty focus styleboxes from `PanelTheme`'s focus ring — keyboard focus visible always, not only after couch mode injects it.
- [x] **440 [P2 M] Focus walks straight.** Audit Tab/arrow traversal in every panel; `scripts/smoke_ui_focus.gd` walks `focus_next` chains for cycles and dead ends.
- [x] **441 [P2 M] One toast region.** Reconcile `TOAST_STACK_H=160` vs the `BOTTOM_LEFT_STACK` min-height 320 — one region owner; multi-line toasts never clip under an open left panel.
- [x] **442 [P2 M] Empty states with a face.** Procedural line-art tank sketch (Control `_draw`, token colors) for Mind-empty, Notifications-empty, and the empty shelf hero — dim labels become moments.
- [x] **443 [P2 S] Font scale coverage A.** Route raw `font_size` 10/11/12 overrides through `PanelTheme.scaled_size` in library/notifications/adopt.
- [x] **444 [P2 S] Font scale coverage B.** Same in residents/mind/chronicle/tank_menu; then a smoke asserts no `add_theme_font_size_override` with a literal outside `PanelTheme` helpers.
- [x] **445 [P1 S] One shadow for text-over-tank.** Single HUD text outline/shadow token applied to hover names (3px outline today), follow symbols (6–8px), and captions (4px) — three dialects become one.
- [x] **446 [P2 M] Panels enter from their edge.** `PanelTheme.transition_panel` gains a direction: left panels slide +8 px from the left, right from the right, modals stay scale+fade. Reduced motion: fade only, as now.
- [x] **447 [P3 S] One frost.** `glass_panel.gdshader` blur radius and `modal_scrim.gdshader` blur share one constant — two frost strengths currently coexist.
- [x] **448 [P2 S] Scenario grid, no 1-col flash.** Compute `scenario_picker.gd` grid columns before first layout; card min-width becomes a token.
- [x] **449 [P3 S] Scenario prose clamps.** Card bodies clamp to 3 lines with ellipsis + a "more" expansion — long scenario prose currently stretches cards unevenly.
- [x] **450 [P2 S] Footer that fits.** `ControlsHint` wraps to two lines on narrow widths with icon + short-verb form; no mid-word `clip_text` truncation.
- [x] **451 [P1 M] Pseudo-loc smoke.** `scripts/smoke_ui_overflow.gd`: pseudo-localization at 1.4× length across chips, tabs, footer, buttons via 409's harness; fails on clip/overlap.
- [x] **452 [P2 M] Library breathes at 1100.** Below 1100 px the library's 3-pane collapses to list+preview with the genome in a drawer.
- [x] **453 [P3 S] Plate captions.** Library preview-plate caption gets a proper token style (today: raw font 11 + local color).
- [x] **454 [P2 S] Vessel cards show vessels.** `vessel_picker.gd` cards render silhouettes via `tank_preview.gdshader` (122) instead of text-only size bands.
- [x] **455 [P2 S] Disc legend.** Tank-card status discs (0.42/0.76/0.46 greens today) get a hover legend tooltip naming each state.
- [x] **456 [P3 S] Card actions on hover.** Rename/duplicate/delete become drawn glyph buttons revealed on card hover/focus (full-time text row goes away).
- [x] **457 [P2 S] One z-index law.** `scripts/ui_layers.gd` constants file for the documented 0–500 bands; every overlay references it (coachmark-490 vs tutorial-500 style collisions end).
- [x] **458 [P2 S] One teaching voice.** Walkthrough step cards adopt the TooltipPanel theme — tooltips and coachmarks currently speak two visual languages.
- [x] **459 [P2 M] Controller menu mirrors the rail.** `controller_menu.gd` destinations grouped under the rail's five groups (create/world/appearance/system/alerts) with group headers — flat list becomes a map.
- [x] **460 [P3 M] Prompt glyphs.** Drawn gamepad prompt set (A/B/X/Y, dpad, bumpers) in the 430 icon family; used by controller menu + footer hints.
- [x] **461 [P2 S] Idle dim that dims.** Mobile idle dim deepens (α 0.88 → 0.6) and chrome slides out 4 px; any touch restores instantly. Reduced motion: fade only.
- [x] **462 [P2 S] Safe-area honesty.** Move `main.tscn`'s absolute `offset_top=52` / `offset_right=-72` assumptions into the first `_safe_pad()` relayout so notched devices never see the desktop constants.
- [x] **463 [P3 S] Slider ticks.** Tick marks at defaults + notable values; value bubble while dragging (one `PanelTheme` slider builder).
- [x] **464 [P3 S] The press.** Buttons nudge content 1 px down while pressed (token-driven; pixel-honest tactility).
- [x] **465 [P2 S] One rule.** Section-header rules unify (thickness/alpha) via `PanelTheme.section_header`; panels currently draw three variants.
- [x] **466 [P2 S] Width discipline.** Audit every panel against `PANEL_MIN_W=360`/`MAX_W=520` at all breakpoints; fix offenders (library and settings both escape).
- [x] **467 [P3 S] Popovers point.** `ChipPopup` stylebox → tokens + an arrow nub pointing at its chip.
- [x] **468 [P2 S] Multi-view divider.** The 397 divider line + gutters become a `PanelTheme` token pair.
- [x] **469 [P3 S] Hover names everywhere or nowhere.** Audit hover-name outlines across fish/plants/props for the one 445 style; remove the stragglers.
- [ ] **470 [P1 M] The UI matrix capture.** 409's harness runs every panel × {default, paper, high-contrast, couch} × 2 window sizes; goldens filed in the ledger — the §13 exit exam. *(Still open — long capture; not in this template-first pass.)*

## §14 Coherence, proof, and sign-off (471–500)

The pass is done when the *whole frame* survives scrutiny — every look, every
scenario, every vessel — and when the claim "so real it hurts" has a number
attached (491). Run these after §02–§13, in order.

- [x] **471 [P1 M] New materials under every look.** Silicone (101), foam (032), shadows (002), surface field consumers: captured under all 11 looks; `iaq_look_flat` flattening verified per look. One ledger row each.
- [x] **472 [P1 M] Pixel-look regression gate.** Full `scripts/visual_baseline_matrix.sh` diff after §02–§06: zero drift outside intentionally-touched regions, `tools/look_diff.py` heatmaps filed.
- [x] **473 [P1 S] Colorblind pass.** New UI colors (§13) and new status cues run the protan/deutan/tritan check (the `smoke_species_identity.gd` idiom, pointed at UI tokens).
- [x] **474 [P1 S] Reduced-motion ledger complete.** 354's table covers every motion item in this doc, each naming its gate; spot-check six by running with reduced motion on.
- [x] **475 [P1 M] Fish perf unchanged.** `dev/fish_behaviour_probe.tscn` with `FISH_PROBE_SPLIT=1` before/after §07: frame timings within ±5 %.
- [x] **476 [P1 M] Look cost table.** `dev/look_cost_probe.gd` per look after §02–§03; ceilings recorded; any look that regressed >10 % gets its new terms tier-gated.
- [x] **477 [P1 S] Footprint clean.** `dev/footprint_probe.gd` across all scenarios after §05–§06 — real `mesh.get_faces()` vertices, zero escapes.
- [x] **478 [P1 S] Size budget.** Base app measured after icon bakes and props: under 500 MB with margin noted in the ledger.
- [x] **479 [P2 M] Style guide addendum.** STYLE_GUIDE sections for: silicone/foam materials, analytic shadow language, the icon law (430), the token law (§13) — so the rules outlive the pass.
- [x] **480 [P2 S] AGENTS.md gotchas.** One line each for the new probes (silhouette 007, surface field 060, panel captures 409) in the gotchas list.
- [x] **481 [P1 S] INDEX registration.** This doc + its ledger rowed into `docs/INDEX.md` under Look/feel (done at authoring — verify it survived).
- [x] **482 [P2 S] Changelog entry.** CHANGELOG section for the pass, grouped by the §-structure, written as player-visible changes.
- [x] **483 [P1 M] Scenario heroes (full roster).** Capture each scenario at its 386 framing; one-line verdict each in the ledger; fix the three weakest framings found. (Was titled “Eighteen heroes” when the roster was 18; now covers all 44.)
- [x] **484 [P1 M] Seventeen vessels.** Capture each vessel preset with its 108/132 kit; verdicts; fix the three weakest.
- [ ] **485 [P1 M] Roster re-shoot.** `scripts/fish_portrait_roster.sh` full batches after §07; confirm 259's worst-ten pairs now separate; file the sheets. *(In progress — 17 batches running.)*
- [x] **486 [P1 S] Plant coverage 100 %.** 299's constructor table shows no catalog species on a generic fallback (or documents the accepted exceptions).
- [x] **487 [P2 M] The day strip.** Dawn/noon/dusk/night captures of one rich scenario with §03 landed; verdicts on shadow direction (064), temperature ramp (080), golden hour (096).
- [x] **488 [P2 M] Day 90 vs day 1.** Simulate an aged tank (existing long-run tooling): scratches, cap maturity (169), mulm berms (143), film wear all present in the day-90 capture and absent at day 1.
- [x] **489 [P2 S] Fresh means fresh.** Day-0 capture audit: no aging effects leak into a new tank (the inverse of 488).
- [ ] **490 [P2 M] Photo-mode portfolio.** Ten photo-mode exports across scenarios judged against the reference shots in `marketing/sources/`; verdicts per frame. *(Needs Matthew photo-mode judgment.)*
- [ ] **491 [P1 M] The blind test.** Six game captures shuffled with six real-tank photos from `marketing/sources/`; score human guesses; record the confusion rate in the ledger. This is the "so real it hurts" metric — re-run it whenever someone asks if the pass worked. *(Needs human evaluators.)*
- [x] **492 [P1 S] No baseline hiding.** Any guard failure from this pass is fixed or its item reverted; `scripts/smoke_baseline.txt` stays empty.
- [ ] **493 [P1 S] Suite stays fast.** The ~10 new smokes keep the full `run_smokes.sh` under ~330 s or get sharded; timing recorded.
- [x] **494 [P1 S] Overlap reconciliation.** Every item ticked as `(already shipped: …)` or `(owned by: …)` is re-verified against the named doc; counts in this doc's header updated.
- [x] **495 [P1 S] BEAUTY handshake.** §13 items that collided with BEAUTY 1701–1800 are ticked in both docs pointing at one implementation.
- [x] **496 [P1 S] HOLISTIC handshake.** §05/§06 collisions with HOLISTIC #063–#079 resolved the same way.
- [x] **497 [P1 S] Close the directions.** `VISUAL_DIRECTIONS_20.md` statuses for #8/#9/#10 updated with dates and pointers to 386/381/383.
- [x] **498 [P1 S] Ledger completeness.** Every ticked item has a capture path + verdict line; a script counts ticked-without-evidence and reports zero.
- [ ] **499 [P1 M] The final look.** Four-angle inspect of the flagship scenario at pure defaults, printed large, judged in one sitting. If anything makes you wince, it gets an issue — then this ticks.
- [x] **500 [P1 S] Close-out.** Completion stats, three lessons learned, and a pointer to whatever this pass proved should come next — written at the top of the ledger.

