# Godot 4.6 rendering pipeline

Doc map: [docs/INDEX.md](../docs/INDEX.md). Clocks and sim layers:
[ARCHITECTURE.md](../ARCHITECTURE.md). Render + carve details:
[docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md) §11 (looks) and the
shaders map in the root [README.md](../README.md).

The look is a **3D voxel scene rendered through a 2D post chain**. Default
look is **pixel**: `palette_quantize.gdshader` snaps to a 48-color palette
with Bayer dither. Ten painterly looks swap that pass (and optional finish /
pigment side buffers) via `RenderLook` — same World, different canvas
shader. The internal sim runs continuous; the final pixel grid emerges from
the post pass, not from hand-authored sprites.

**Engine:** Godot **4.6+** (`project.godot` `config/features` = `4.6`,
Mobile renderer). CI / CONTRIBUTING pin **4.6.3**.

## Pipeline

```
  Camera3D in SubViewport (TankConfig default 1024×576)
        │ renders voxel World to a low-res texture
        ▼
  PostViewport / PostDisplay (TextureRect)
        │ canvas pass from RenderLook:
        │   pixel → palette_quantize(.gdshader / _potato)
        │   else  → look_*.gdshader (+ optional finish on Display)
        │ watercolor / ink also drive FlowScreen + PigmentField
        ▼
  Display (TextureRect)
        │ blit / finish; nearest for pixel, linear for painterly looks
        ▼
  Window (nearest-neighbor upscale to 1536×864)
```

Shipping internal size is **1024×576** (`TankConfig.render_width/height`).
512×288 is the beauty / first-launch **mid** fidelity tier, not the
default. Adaptive quality can step potato (256×144) through desktop.
`Shift+L` cycles looks; `TankConfig.render_look` persists the choice
(default `"pixel"`). Capture: `VISUAL_CAPTURE_LOOK=<id>` with
`scripts/dev_run.sh` → `dev/visual_capture.tscn`.

Shader inventory (recount when it drifts): **53** `.gdshader` + **23**
`.gdshaderinc` under `godot-project/shaders/` ([docs/INDEX.md](../docs/INDEX.md)).

## Looks (11)

Registry: `scripts/render_look.gd` `LOOKS`. Pixel is the contract look
([style-guide/STYLE_GUIDE.md](../style-guide/STYLE_GUIDE.md)); other looks
must not change pixel behaviour.

| Id | Pass shader | Notes |
|---|---|---|
| `pixel` | `palette_quantize.gdshader` (+ `_potato`) | Locked 48-color palette, nearest filter |
| `watercolor` | `look_watercolor.gdshader` (+ lite / finish) | Pigment field + flow map; heaviest |
| `ink` | `look_ink.gdshader` | Sumi / rice paper; shares watercolor finish |
| `gouache` | `look_gouache.gdshader` (+ finish) | Opaque body colour |
| `woodblock` | `look_woodblock.gdshader` (+ finish) | Print / block cut |
| `stained_glass` | `look_stained_glass.gdshader` | Lead-line colour panes |
| `pastel` | `look_pastel.gdshader` | Soft chalk |
| `storybook` | `look_storybook.gdshader` | Illustrated page |
| `cyanotype` | `look_cyanotype.gdshader` (+ finish) | Blue print |
| `lantern` | `look_lantern.gdshader` | Warm night glass (keeps dark UI tokens) |
| `oil` | `look_oil.gdshader` (+ finish) | Impasto grade |

## Shaders (core map)

| File | Purpose |
|---|---|
| `palette_quantize.gdshader` | Pixel look. Snaps to nearest of 48 palette colors (Bayer / pattern dither, region-aware banks, outline, CRT, filmic shoulder). |
| `palette_quantize_potato.gdshader` | Low-tier pixel path (capped search, fewer extras). |
| `look_*.gdshader` | Painterly pass (+ `*_finish`, `look_watercolor_lite`). Shared math in `look_common.gdshaderinc`, `region_classify.gdshaderinc`, `paper.gdshaderinc`. |
| `voxel.gdshader` / `voxel_mm` / `voxel_translucent` / `voxel_fauna_*` | Unshaded, face-based brightness (top 100%, sides 82% / 68%, bottom 50%). Cubes self-light without a directional light fighting the palette. |
| `water` / `glass` / `caustics` / `substrate_*` / `surface_ripple` / `bubble` / `god_ray` / `foliage*` | In-tank materials (not the post look). |
| `circle_mask.gdshader` | PiP portal — circular feathered cutout for the follow-camera bubble. |
| `flow_screen` / `pigment_*` / `display_finish` / `display_sharp` | Look side-buffers and blit helpers. |

Palette PNGs: regenerate with `python3 make_palette.py` → `palettes/*_48.png`
(nine biotope palettes today). See the root README “shaders (the pipeline)”
section for the full material list.

## Scene structure (current — Godot 4.6, 3D)

```
Main (Node)                          # main.gd, root
├── SubViewport (1024×576 default)   # the actual 3D scene
│   └── World (Node3D)               # world.gd, builds substrate + plants + creatures
│       ├── WorldEnvironment         # palette-friendly soft env
│       ├── DirectionalLight3D       # very low energy, fill only
│       ├── Camera3D                 # driven by main.gd's orbit code
│       ├── SimDriver (Node)         # sim_driver.gd, 10 Hz brain tick
│       ├── SubstrateGrid            # nutrient field + voxel substrate
│       ├── Hardscape                # stones, driftwood
│       ├── PlantsRoot               # plant.gd children
│       ├── Fish / Shrimp / Snails   # agent containers
│       └── Waste                    # mulm + detritus
├── PostViewport                     # built at runtime (_ensure_post_pipeline)
│   └── PostDisplay (TextureRect)    # look pass (palette_quantize or look_*)
├── Display (TextureRect)            # blit / optional finish; samples PostViewport
├── FlowScreen / PigmentField        # runtime; watercolor & ink pigment advection
├── PortalContainer (Control)        # PiP follow-cam
├── TopHUD (Control)                 # cluster pills + chip strip
├── Panels                           # Settings / Render / Sound / Library /
│                                    #   FishStore / ScenarioPicker / Walkthrough
├── AquascapeToolPalette             # build-mode dirt/stone/wood/dig
├── ControlsHint (Label)             # bottom-edge keyboard hint
├── MobileHUD                        # bottom-corner touch buttons
└── AmbientAudio
```

The Sim runs at 10 Hz inside `SimDriver._tick()`; every agent's `_process()`
runs at render rate and does smooth heading + speed integration so motion
stays fluid between brain ticks. See the top-level [README.md](../README.md)
for architecture details on the food web, schooling, lifecycles, motion
stability, and persistence.

## Editor setup

| Setting | Value |
|---|---|
| `Rendering / Default Texture Filter` | Nearest |
| `Rendering / Mobile renderer` (preferred for color stability) | Mobile |
| `Display / Window / Stretch / Mode` | canvas_items (aspect expand) |
| `Display / Window / Handheld / Orientation` | sensor |
| `2D / Snap / Snap 2D Transforms to Pixel` | true |
| Project name | walstad loom |
| Main scene | `res://tank_menu.tscn` |
| Features | Godot 4.6, Mobile |

## Quickstart

1. Open Godot **4.6+**, **Import** this `godot-project/` directory.
2. If the palette PNG looks off, regenerate it: `python3 ../make_palette.py`
   (from `godot-project/`) or `python3 make_palette.py` from this folder.
3. Press **F5** — should open the tank menu. Click **+ New tank** / Living tank.
4. Headless smoke (agents): from repo root,
   `./scripts/godot.sh --headless --path shaders-godot/godot-project --script res://scripts/smoke_tank_shapes.gd`.

## Adding a species

Append an entry to `TankConfig.SPECIES_LIBRARY` (core table in
`scripts/tank_species_catalog.gd`, shelf extras in `scripts/species_shelf.gd`;
merged in `tank_config.gd`). **100** playable spawn templates today
([docs/INDEX.md](../docs/INDEX.md); gated by `smoke_species_catalog_parity.gd`).
Required fields: `label`, `description`, `genome` (with at least `species`,
colors, `adult_voxel_scale`, `max_speed`, `preferred_y`). `world.gd` reads
the library at spawn time. `real_species_library.gd` / `real_species_fauna.gd`
are discovery catalogs, not spawn tables.

Then reference the new species by key in any preset's `stocking` dict in
`TANK_PRESETS`, or add a brand new preset. Both the settings dropdown
and the Species & Diet chart pick up the new entry automatically.
