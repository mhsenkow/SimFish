# BEAUTY 2000 — make the loom magical

A 2000-item campaign to make walstad loom look and feel magical. Spec written 2026-11-29 against v0.2.54; Composer works one checkbox at a time.

## Campaign status

| | |
|---|---|
| **Done** | **1562** |
| **Open** | **438** |
| **Total** | **2000** |

Checkbox count verified 2026-12-12 across volumes `01`–`10` (matches [docs/INDEX.md](../INDEX.md)). Per volume: 01 110/90 · 02 68/132 · 03 177/23 · 04 184/16 · 05 181/19 · 06 183/17 · 07 171/29 · 08 176/24 · 09 158/42 · 10 154/46 (done/open). Most remaining work is fluid/pigment (02), look foundations (01), camera/UI (09), and sound/feel/time/QA (10).

## What this campaign is

The centre is a **selectable look system**. The pixel look stays the default and keeps its rules. Beside it comes a **watercolor look** whose water is a pigment field carried by the tank's real current, so fish, food and plants bleed colour downstream. The rest of the list raises everything else: water, light, creatures, plants, hardscape, camera, UI, sound, time.

## Why this is possible now

- The whole post chain is one canvas shader. `main.gd` renders `World` into `SubViewport`, runs `palette_quantize.gdshader` on `PostDisplay` inside `PostViewport`, and blits that to `Display` with nearest filtering. Swapping that one material is how a look changes. It already happens for the potato tier (`_apply_render_config`).
- The fluid is already on the GPU. `TankFlowField.texture()` publishes the Stam solve as the global `iaq_flow_tex` (RGB velocity, A turbulence) through `world._publish_flow_texture`, with helpers in `shaders/flow_field.gdshaderinc`. A watercolor pass can read the same water the fish swim in.
- Region heuristics exist. `palette_quantize.gdshader` already separates water, glass, plant, fauna and room pixels by colour. Looks can share that classifier instead of needing a second render of the scene.

## Decisions already made (do not reopen per item)

- **Pixel is the default and is not changed by looks.** `style-guide/STYLE_GUIDE.md` sections 1–8 bind the pixel look. Every other look gets its own rule block (items 0081–0082).
- **Looks are post passes.** No look adds a second 3D render of `World`. The project uses the `mobile` renderer and screen-texture reads in spatial shaders were removed because they never ran there. Looks are `canvas_item` shaders on `PostDisplay` (internal resolution) plus an optional finish pass on `Display` (window resolution).
- **Cubes stay.** No item replaces voxel bodies, adds moving voxels to a fish, or imports meshes. The watercolor look paints over the cubes.
- **New names are fixed here** so 2000 items agree:
  - `scripts/render_look.gd` (`RenderLook`), `TankConfig.render_look`, `TankConfig.render_look_params`
  - `shaders/region_classify.gdshaderinc`, `shaders/look_common.gdshaderinc`, `shaders/paper.gdshaderinc`, `shaders/palette_lookup.gdshaderinc`
  - `shaders/look_watercolor.gdshader`, `look_watercolor_lite.gdshader`, `look_watercolor_finish.gdshader`
  - `shaders/flow_screen.gdshader` → viewport `FlowScreen` → uniform `flow_screen_tex` (RG screen velocity, B turbulence, A water coverage)
  - `scripts/pigment_field.gd` (`PigmentField`), `shaders/pigment_step.gdshader`, viewports `PigmentA`/`PigmentB`, uniform `pigment_tex`, API `PigmentField.stamp(world_pos, radius, color, strength)`

```mermaid
flowchart LR
  world[World in SubViewport]
  flow[iaq_flow_tex 3D]
  fscreen[FlowScreen low res]
  pig[PigmentField ping pong]
  pass[Look pass on PostDisplay]
  up[Upscale to window]
  fin[Finish pass on Display]
  world --> pass
  flow --> fscreen --> pig --> pass
  world --> pig
  pass --> up --> fin
```

## Item format

`- [ ] **NNNN [P# E] Title.** What to change and where.`

- `P1` foundation or large visible gain, `P2` clear gain, `P3` flourish.
- `S` under an hour, `M` an afternoon, `L` more than a day. For `L`, write a short plan and confirm it first.
- An item is done when the named change exists, the section's **Verify** command runs clean, and nothing in **Guards** below regressed. Then tick it and commit: `BEAUTY_2000 #NNNN <title>`.

## How Composer works this list

1. **One item per commit.** Read the files the item names before editing. Symbols were taken from an inventory on 2026-11-29; line numbers will drift, so match by name.
2. **Grep before building.** This list was not checked item by item against the older backlogs (`AESTHETICS_IDEAS`, `VISUAL_POLISH_200_IDEAS`, `REAL_TANK_FIDELITY_200`, `HOLISTIC_FINISHING_PLAN_400`, `CREATURE_MOTION_700`, `PLANT_NATURALISM_1000_IDEAS`). Sections 07–20 will overlap some shipped work. If the behaviour already exists, tick the item as `[x] (already shipped: DOC #N)` and move on. Do not rebuild it.
3. **Foundations first.** Do the shortlist below in order. Sections 02–05 depend on 01. Section 03 depends on 0201–0220.
4. **Look at it.** Every visual item ends with a capture through `scripts/dev_run.sh` (isolated user data). Judge the PNG, not the assertion.

## Guards (true after every item)

- `./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/compile_check.gd` reports zero failures.
- `./scripts/check_warnings.sh` stays at zero warnings.
- `scripts/run_smokes.sh` shows no new failure; `scripts/smoke_baseline.txt` stays empty.
- The pixel look renders exactly as before unless the item is in section 06 or says otherwise.
- No comments in `project.godot`. New shader globals go in `[shader_globals]` comment-free; `smoke_autoload_contract.gd` still passes.
- New `class_name` → run the editor rescan (`--headless --editor --quit`) before headless scripts.
- New smokes use `TestSupport.Suite`. Helpers are never named `smoke_*`.
- No new moving voxels per fish (`docs/MOTION_BUDGET.md`). Base app stays under 500 MB.
- Motion added by an item respects `AccessibilityRuntime.reduced_motion_enabled()`.

## Verify commands

```bash
# compile everything
./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/compile_check.gd
# every shader parses (includes too)
./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://dev/shader_check.gd
# shipped-look capture through the real main.tscn, isolated save data (opens a window; not headless)
VISUAL_CAPTURE_LOOK=watercolor VISUAL_CAPTURE_SCENARIO=valli_jungle \
  scripts/dev_run.sh --path shaders-godot/godot-project res://dev/visual_capture.tscn
# four angles
scripts/dev_run.sh --path shaders-godot/godot-project res://dev/inspect.tscn -- settle=240
# scenarios x day/night
scripts/visual_baseline_matrix.sh
# focused smokes
scripts/run_smokes.sh --include look
```

`VISUAL_CAPTURE_LOOK` does not exist until item 0061. `dev/visual_capture.gd` is driven by `VISUAL_CAPTURE_*` environment variables and writes `metrics.txt` (one `FrameMetrics` line per angle) beside the PNGs. Captures are deterministic except for particle phase, so compare `metrics.txt` and look at the image; do not expect byte-identical PNGs.

## Do these first, in this order

- 0021–0022 extract the region classifier and prove the pixel frame did not change
- 0001–0004 look registry, saved look, parameter store
- 0011–0016 swap the post material by look, add the finish pass, filter policy
- 0061–0062 `VISUAL_CAPTURE_LOOK` and per-look baselines
- 0071–0073 registry and "pixel unchanged" smokes
- 0081–0082 style guide scoping
- 0101–0104 watercolor wash skeleton in pigment density on paper white
- 0111, 0121–0122, 0131, 0141, 0171 Kuwahara wash, paper, wet edge, granulation, reserved whites
- 0201–0203 the `FlowScreen` spike (can a canvas shader sample `iaq_flow_tex`?), with the CPU fallback in 0204
- 0211–0214, 0221–0223, 0241 pigment buffers, advection, and the first composite into water
- 0031–0032 Look tab with generated sliders
- 0501–0506 expose the pixel-look knobs that exist in the shader and have no setting

## Volumes

- [01_LOOK_SYSTEM_AND_WATERCOLOR.md](01_LOOK_SYSTEM_AND_WATERCOLOR.md) — 0001–0200: look system; watercolor wash, paper, edges, pigment
- [02_FLUID_PIGMENT_AND_MATERIALS.md](02_FLUID_PIGMENT_AND_MATERIALS.md) — 0201–0400: flow-carried pigment water; how each material paints
- [03_MORE_LOOKS_AND_PIXEL_OPTIONS.md](03_MORE_LOOKS_AND_PIXEL_OPTIONS.md) — 0401–0600: nine more looks; pixel shader options
- [04_WATER_AND_LIGHT.md](04_WATER_AND_LIGHT.md) — 0601–0800: water body and surface; caustics, rays, light
- [05_PARTICLES_GLASS_ROOM.md](05_PARTICLES_GLASS_ROOM.md) — 0801–1000: suspended matter and bubbles; glass, reflections, room
- [06_FISH.md](06_FISH.md) — 1001–1200: fish shading, pattern, fins, faces; one signature pass per species
- [07_INVERTS_AND_PLANTS.md](07_INVERTS_AND_PLANTS.md) — 1201–1400: shrimp, snails, corals, eggs; plant shading, health, growth
- [08_PLANT_SPECIES_AND_HARDSCAPE.md](08_PLANT_SPECIES_AND_HARDSCAPE.md) — 1401–1600: every plant, floater and alga; substrate, stone, wood, ornaments
- [09_CAMERA_AND_UI.md](09_CAMERA_AND_UI.md) — 1601–1800: camera, composition, photo mode; UI chrome and menus
- [10_SOUND_FEEL_TIME_QA.md](10_SOUND_FEEL_TIME_QA.md) — 1801–2000: sound, touch, magic moments; time, weather, performance, accessibility, QA
