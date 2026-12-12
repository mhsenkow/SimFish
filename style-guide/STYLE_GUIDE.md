# walstad loom pixel-art style guide

Rules for the game's default look: **pixel art with sim depth underneath**.
The continuous 3D sim feeds a palette-quantize + dither pass that lands on a
**48-color** biotope palette (chunky pixels, nearest upscale). Animation comes
from physics, not sprite frames.

- **Play / download:** [README](../README.md)
- **Docs site:** [mhsenkow.github.io/SimFish/docs](https://mhsenkow.github.io/SimFish/docs/)
- **Doc map:** [docs/INDEX.md](../docs/INDEX.md) (operational facts through **v0.2.56**)

Sections 1–8 bind the **pixel look**, including the Don'ts. Other looks
(watercolor today; more later) have their own rule blocks and do not inherit
those Don'ts. Pixel stays the shipping default.

Color/light measurements (archive):
[docs/archive/passes/COLOR_AND_LIGHT_20261008.md](../docs/archive/passes/COLOR_AND_LIGHT_20261008.md).

## 1. Resolution & camera

Supported **internal fidelity tiers** (16:9), enforced by
`render_resolution_audit.gd` and stepped by adaptive quality:

| Tier | Internal grid | Notes |
|---|---|---|
| potato | `256 × 144` | Adaptive floor / weak devices |
| compact | `384 × 216` | Design-intent chunky grid (≈1/5 of 1080p) |
| mid | `512 × 288` | First-launch beauty default (`AestheticsRuntime.BEAUTY_DEFAULTS`) |
| high | `768 × 432` | Mid–high adaptive step |
| desktop | `1024 × 576` | **Shipping `TankConfig` default** |

- Post-process SubViewport must match the 3D internal size (never the window).
- **Upscale:** nearest-neighbor only (`TEXTURE_FILTER_NEAREST` on the display
  blit). No bilinear. Optional `integer_upscale` letterboxes to an exact N×
  block so resized windows do not shimmer or blur pixel edges.
- **Pixel aspect:** 1:1 square.
- **Camera framing:** the tank fills ~70% of the viewport. Leave room above (lid, fixture, room beyond) and below (stand + cabinet) like the reference photo.
- **Above/below water split:** the meniscus line is exactly **1 pixel tall**, value-shifted brighter on the day side. Sample it from the SPH surface field, snapped to the nearest internal row.

## 2. Palettes — three biotopes

Each biotope has a 48-color master palette derived from a 12-color base (warm, cool, neutral, accents) × 4 value steps. Hex codes below are starter values — tune by eye.

### 2a. Planted (your tank — green-lush, neutral water)

```
Water cool ramp:    #0b1a22  #163040  #23475a  #356379  #4b8095  #69a1b3  #92c3d0  #c5e2e7
Plant green ramp:   #10261d  #1b3d2e  #2c5f47  #3f7c50  #5a975c  #7ab372  #a4cf8c  #d5e5ad
Substrate browns:   #1a120c  #2c1f15  #432f1f  #5d4128  #785538  #95714e  #b18f6a  #cdb088
Stone grays:        #161c1d  #222b2d  #313e40  #435456  #586d6f  #718789  #8ea3a4  #b3c4c3
Glass/highlight:    #ffffff  #e0eef2  #b9d6df
Tannin tint (mul):  #d8b888  (multiplied over water ramp at high tannin levels)
Fish accents:       #cf5353  #df9648  #e5c86b  #348875  #4b67bf  #8053a1  #bc5a88
```

### 2b. Blackwater (Rio Negro vibe — tea-stained, low-light)

```
Water:              #0a0907  #15110b  #251c10  #382a14  #4d3a1c  #6a5128  #8c7042  #b9986a
Substrate:          #0c0905  #1a130a  #2b2014  #3d2f1e  #57442d  #735c40  #927758  #b29575
Plant (sparse):     #0e1a0d  #1b2d18  #2c4527  #4a6738  #6c894e  #95ad6f
Light shafts:       very thin, only top 30% of column, dust-mote dither.
```

### 2c. Hard alkaline (Tanganyika-style — pale rock, clear blue-green water)

```
Water:              #0d1f25  #1a3947  #2e5a6e  #467c92  #62a1b4  #87c2cf  #b3def0
Substrate (sand):   #2a2620  #423d34  #5d574b  #7c7466  #9e957f  #c0b899  #ddd6b5
Stone (light):      #4a4943  #6b685d  #8b8678  #aaa595  #c5c0b0  #ddd9c8
Plant: very limited (Vallisneria green) — rock biotopes are sparse on plants.
```

Store palettes as 48×1 RGBA PNGs. Lookup in shader is `texture(palette, vec2(index/48.0, 0.5))`.

## 3. Dithering rules

- **Bayer 4×4** for: water turbidity haze, light attenuation gradient with depth, plant volume shading, tank-glass reflection falloff.
- **Blue-noise dither** for: detritus suspension, fish scale shimmer, bacterial cloudy-water bloom (organic, less patterned).
- **No dither** for: hard edges (glass frame, hardscape silhouettes, fish body outlines).
- Dither only happens at the quantization step in the shader — never bake into sprites.

Player options, and what a new tank uses:

- **Pattern** `dither_pattern` 0, Bayer mix. Also 1 Bayer 2×2, 2 coarse, 3 clustered, 4 lines, 5 hatch, 6 checker, 7 halftone, 8 stipple.
- **Strength** `dither_strength` 0.72.
- **Blue noise** `blue_noise_amount` 0.45, mixed in on low-saturation regions.
- **Water, bed, room patterns** default −1, which means follow the global pattern.
- **Angle** 0, **flow** 0, **animate** 0. Off.
- **Fauna** `dither_fauna` 1, so creatures keep the full dither.
- **Gradient only** and **shadows only** are 0. Off.
- **Cell size** `dither_cell_user` 1.

Bayer 4×4 matrix (divide by 16):

```
 0  8  2 10
12  4 14  6
 3 11  1  9
15  7 13  5
```

## 4. Pixel grid conventions

- **Fish body length:** 6–24 pixels (tetra-sized → adult cichlid). Eye is always a single pixel.
- **Plant stem segment:** 1px wide, 3–6px tall per L-system unit.
- **Plant leaf:** 2–5px wide, dithered interior for volume.
- **Substrate grain:** 1px = one cell. Substrate fills full pixels except at the angle-of-repose slope, where 50% dither edges feather it.
- **Bubble:** 1px (microbubble), 2×2 (small), 3×3 cross-shape (medium), 4×4 with 1px highlight (large). Bubbles wobble by ±1px laterally as they rise.
- **Hardscape:** silhouettes hand-authored, internal shading procedural from the palette ramp.

## 5. Animation and outlines

- **No keyframed sprite animation for sim entities.** Fish swim because the sim moves them; plants sway because flow tilts them; bubbles rise because particles rise. Animation is a side effect of physics.
- **Hand-authored** only for: water-change pouring, scoop tool, UI feedback, photo flash.
- **Sub-pixel motion shows up as dither pattern shifts** — this is the shimmer effect. Do not damp sub-pixel motion in the sim just because the screen snaps to integers; that's what creates the life.
- Leaf sway holds on a whole pixel until it has clearly moved on, so a one-pixel shiver does not flicker.

Outlines, and what a new tank uses:

- **Global outline** `outline_strength` 0. Off.
- **Creature outline** `creature_outline_strength` 0.34. On, so fish stay readable. It lifts a little more when a fish is under six pixels tall.
- **Colour** `outline_color_mode` 0, the current edge. 1 is a darker step of the fill, 2 is a fixed ink.
- **Light side** `outline_selout` 0. Off.
- **Exterior only** `outline_exterior` 0. Off.
- **Plants** `plant_outline_strength` 0. Off.
- **Hardscape** `hardscape_outline_strength` 0. Off. A drawn stone look is about 0.3.
- **Thickness** `outline_px` 1. **Drop shadow** and **debug** are 0. Off.
- **Night glow** `glow_outline` 1, but it only shows when the tank is dark.
- **Haze** `outline_haze` 0. Off.

## 6. Lighting

- Per-column light attenuation: `I(y) = I0 * exp(-k * (depth + turbidity*scale))`.
- Output light value modulates palette **index**, not RGB — slides you down the palette ramp, preserving the limited-palette look. Never multiply RGB directly.
- Caustics: a slow scrolling 1-bit noise mask added to substrate value, weighted by surface flatness.

## 7. Reference checklist (what the fishing-game image gets right)

- Clean horizon meniscus line, sharp 1px transition.
- Above-water palette warmer + lighter; below-water cooler + darker, but **same value range** so it doesn't feel like two games stitched together.
- Tiny silhouette fish underwater — readable as fish at 4–6px. Aim for the same.
- Sky and clouds use the *same* palette ramp as water, just shifted. The unity of the palette is what makes it feel composed.

## 8. Don'ts

- No outlines that aren't black or palette-darkest.
- No anti-aliasing.
- No HDR bloom on anything except point lights + bubble highlights.
- No more than 48 colors on screen at any time, ever. Counter that in a debug overlay.
- No baking sim motion into spritesheets — it kills the emergence.

## Color relationships

Warm beam cores and cool shaded planes should make each other read more clearly.
Reflect the material pigment in broad light; reserve near-white for small catches.
Keep animal markings intricate and hue-stable as they turn. Use emerald, sage and
pale gold to separate leaf planes, and quiet earth/slate around vivid accents.
See [the color and light pass](../docs/archive/passes/COLOR_AND_LIGHT_20261008.md) for the
Chevreul reference, implementation, and validation limits.

## 9. Watercolor look

These rules bind the watercolor look only. The pixel look does not follow them.

- Paper is the lightest value. Pigment only darkens.
- A wash is soft inside and dark at its dried edge.
- There is no pure black. The darkest note is still tinted.
- Highlights are unpainted paper, not a white paint.

## Icon law (UI nav)

HUD and panel chrome use **drawn** marks — not emoji, not IBM Plex placeholders.

- **Grid:** design on a **12×12** pixel grid; ship as **36×36** PNG (`Image.INTERPOLATE_NEAREST`, 3× scale).
- **Stroke:** **1–2 px** (at 12×12); one weight per icon family; no tapered or filled blobs unless the glyph is intentionally solid.
- **Corners:** prefer **square** or **single-pixel** radii; avoid round icons that read as a different product.
- **Color:** white (`#FFFFFF`) on **transparent**; Godot tints via `icon_*_color` — do not bake theme colors into the PNG.
- **Source of truth:** `assets/ui/nav/*.png` + `scripts/ui_nav_icons.gd` patterns; `UiIcons.apply_rail_button` uses nav assets when present, ASCII/label fallback otherwise.
- **No emoji in UI chrome:** rail, tabs, and tool marks use this set — not 🐠 ⚙️ or system emoji fonts.

## Silicone & foam materials

**Silicone** is a wet translucent bead, not a dark voxel filler. Shader: `shaders/silicone.gdshader` on `SiliconeSeam` / `SiliconeCorner` / `SiliconeBase`. Warm grey base, fresnel specular catch, light rim SSS; bead width may vary ±15 % along the run (hand-applied). Per-vessel tint comes from `TankConfig` (clear-grey vs black). Corners use a concave fillet profile — three stepped voxels, not one slab.

**Foam** reads at agitated surfaces: return flow, filter lips, water changes. Bubbles are palette-quantized 1–4 px sprites (see §4 bubble sizes); persistent strips follow surface slope from `iaq_surface_tex`, not a one-shot particle only. Strength tracks turbulence — calm tanks show a thin meniscus line; heavy flow adds a bright frayed edge on the water ramp, never grey paste outside the biotope palette.

## Analytic soft-shadow language

Tank shadows are **capsule/ellipse projections** on the substrate plane, combined with a smooth union — not stacked opaque discs. Include: `shaders/soft_shadow.gdshaderinc`. Inputs: world XZ, capsule center, axis direction, half-length, radius, softness. Output strength is in **[0, 1]** (1 = darkest core). Union uses `soft_shadow_union` so overlaps darken once. Direction follows the same time-of-day light vector as caustics (item 064). Consumers modulate **palette index** under the shadow, matching §6 — do not multiply raw RGB on quantized pixels.

## UI token law (VISUAL_TRUTH §13)

All player-facing chrome routes through **`PanelTheme`** — panels must not invent local radii, colours, or font sizes.

| Token family | Values | Use |
|---|---|---|
| Spacing `SPACE_1..6` | 4 / 8 / 12 / 16 / 24 / 32 px | Margins, separations, gaps |
| Corners `CORNER_CHIP` / `PANEL` / `MODAL` | 4 / 10 / 12 px | Chips & tooltips / docked panels & popovers / centred modals |
| Type scale | 11–34 px via `scaled_size()` | Never raw `font_size` literals on panels |
| Colour roles | `token_bg()`, `token_border()`, `fg_for(role)` | Background, border, title/section/label/value/dim |
| Elevation | `ELEVATION_HUD` / `PANEL` / `MODAL` | Shadow on chrome surfaces |

**Rules:** `apply_panel_chrome` / `panel_card` / `make_panel_shell` for side panels; `make_toast_style` for transient HUD messages; `chip_popover_stylebox` for chip popovers; `make_ticked_slider` for instrument sliders. Controls that restyle on paper/high-contrast carry `fg_role` and `panel_chrome` meta. Nav marks follow **Icon law** above — no emoji in rail, tabs, or tool chrome.

## Glossary

- **Wash.** A flat or softly graded area of one pigment.
- **Glaze.** A transparent layer that darkens what is already there.
- **Granulation.** Pigment settling into the tooth of the paper.
- **Wet edge.** The darker rim where a wash dried.
- **Backrun.** A bloom where wet pigment pushes into a drying edge.
- **Boil.** A small repeated wobble in a line or a wash, like a drawing that is alive.
