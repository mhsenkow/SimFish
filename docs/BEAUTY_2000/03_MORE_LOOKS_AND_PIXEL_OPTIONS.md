# BEAUTY 2000 · Volume 03 — more looks and pixel-look options (0401–0600)

Rules, format and guards: [README.md](README.md).

## 05 · Nine more looks (0401–0500)

Each look is one registry entry, one pass shader, an optional finish shader, a rule block in the style guide, and a baseline row. All reuse `region_classify`, `look_common`, `paper` and (where noted) `PigmentField`. Build a look only after section 01 and items 0101–0131 exist.

**Verify:** `VISUAL_CAPTURE_LOOK=<id>` on `valli_jungle` day and night, plus `dev/shader_check.gd`.

### 5.1 `ink` — sumi-e ink wash

- [x] **0401 [P1 M] Create `shaders/look_ink.gdshader`.** Convert to luma, map through five ink dilutions (`ink_steps`), output a warm black on rice paper (`paper_kind = 3`). Register `ink` with `palette_policy = "limited"`.
- [ ] **0402 [P1 S] One accent colour.** Keep chroma only where the fauna weight is high and saturation exceeds 0.6, mapped to a single vermilion `ink_accent`. Everything else is ink.
- [ ] **0403 [P2 S] Brush line from edges.** Draw `sobel_luma` edges as strokes whose width follows edge strength (1–4 px) and whose alpha breaks up with paper height (dry brush).
- [ ] **0404 [P2 S] Empty water.** Water weight above 0.5 with low detail goes to bare paper. Only depth gradients and the pigment field leave a mark.
- [ ] **0405 [P2 S] Ink bleed from the pigment field.** Composite `pigment_tex` luma as pale grey wash so fish wakes read as ink in water.
- [ ] **0406 [P2 S] Plants as single strokes.** Raise the plant wash radius and posterize to two tones so a leaf is one stroke with a dark tip.
- [ ] **0407 [P2 S] Mist at distance.** Fade far hardscape toward paper using the room weight and luma so the scene has three depth planes.
- [ ] **0408 [P3 S] Seal mark.** In photo mode, stamp a small red square seal with the tank's initials in the lower right, drawn in the finish pass.
- [ ] **0409 [P3 S] Night is inverted.** At night, optional `ink_night_invert` paints pale ink on dark indigo paper.
- [ ] **0410 [P3 S] Style rule and baseline.** Add an "Ink" rule block to the style guide (five greys, one accent, most of the sheet empty) and a baseline row.

### 5.2 `gouache` — flat opaque paint

- [x] **0411 [P1 M] Create `shaders/look_gouache.gdshader`.** Kuwahara radius 3, hard posterize to `gouache_steps` (default 5) per channel in HSV value, no paper white: paint covers the sheet.
- [ ] **0412 [P1 S] Matte colour.** Compress the top 15% of value so nothing glints, and lift blacks to 0.10.
- [ ] **0413 [P2 S] Brush texture.** In the finish pass add directional streaks (stretched noise at a per-region angle) at ±3% value.
- [ ] **0414 [P2 S] Overlapping shapes.** Add a 1-px lighter line on the upper-left of strong edges and a darker one on the lower-right, as thick paint catches light.
- [ ] **0415 [P2 S] Limited palette.** Snap hue to 12 hue families with `snap_to_palette`-style distance; keep value steps separate.
- [ ] **0416 [P2 S] Water as stacked bands.** Water becomes three or four horizontal flat bands by depth, edges wobbling with `flow_screen_tex`.
- [ ] **0417 [P2 S] Caustics as shapes.** Bright caustic patches become flat pale blobs with hard edges.
- [ ] **0418 [P3 S] Poster preset.** `Travel poster` param bundle: 4 steps, strong edge highlight, large vignette to a border colour.
- [ ] **0419 [P3 S] Children's book preset.** 6 steps, soft edges, warm paper showing at a deckled margin.
- [ ] **0420 [P3 S] Style rule and baseline.**

### 5.3 `woodblock` — ukiyo-e print

- [x] **0421 [P1 M] Create `shaders/look_woodblock.gdshader`.** Flat colour areas from posterized Kuwahara, plus a key-block line: dark indigo outlines from `sobel_luma` at 1.5 px with slight misregistration (colour plates offset 1 px from the line).
- [ ] **0422 [P1 S] Bokashi gradient.** A printed gradation from deep Prussian blue at the top of the water to pale at mid-depth, applied in the water region only.
- [ ] **0423 [P2 S] Wood grain.** In the finish pass, faint long horizontal grain modulates flat areas by ±2%.
- [ ] **0424 [P2 S] Eight inks.** Limit to eight inks from `RenderLook.WOODBLOCK_INKS` (indigo, Prussian blue, vermilion, ochre, sap green, grey, pink, black).
- [ ] **0425 [P2 S] Water lines.** Draw the current as thin parallel curved lines following `flow_screen_tex` direction, spaced 10 px, in the water region.
- [ ] **0426 [P2 S] Wave claws at the surface.** Where surface ripple slope is high, add small white hooked shapes along the waterline.
- [ ] **0427 [P2 S] Fish with scale pattern.** In the fauna region, overlay a small repeating scallop pattern at low contrast aligned to the screen.
- [ ] **0428 [P3 S] Title cartouche.** Photo mode: a vertical cartouche with the tank name in the upper right.
- [ ] **0429 [P3 S] Aged paper.** Optional foxing spots and a slight yellowing toward the edges.
- [ ] **0430 [P3 S] Style rule and baseline.**

### 5.4 `stained_glass` — leaded cells

- [x] **0431 [P1 M] Create `shaders/look_stained_glass.gdshader`.** Voronoi cells at `cell_size` (default 14 px), each filled with the mean colour sampled at its seed, and a dark lead line on cell borders.
- [ ] **0432 [P1 S] Cells follow edges.** Jitter seeds toward low-gradient positions so lead lines tend to run along shape boundaries.
- [ ] **0433 [P2 S] Glass glow.** Raise saturation 30% and add a soft inner glow per cell (brighter at the centre).
- [ ] **0434 [P2 S] Smaller cells on life.** Cell size × 0.5 where the fauna weight is high so fish keep their shape.
- [ ] **0435 [P2 S] Light through glass.** Caustic and god-ray brightness modulates cell brightness, so light appears to shine through from behind.
- [ ] **0436 [P2 S] Water cells drift.** Offset water-region seeds by `flow_screen_tex * look_time` at low speed, so the water panes slowly rearrange.
- [ ] **0437 [P3 S] Lead texture.** Lead lines get a faint metallic highlight on their upper edge.
- [ ] **0438 [P3 S] Rose-window vignette.** Optional circular frame with radial cells outside the tank silhouette.
- [ ] **0439 [P3 S] Reduced motion.** Seeds do not drift under reduced motion.
- [ ] **0440 [P3 S] Style rule and baseline.**

### 5.5 `pastel` — chalk on toned paper

- [x] **0441 [P1 M] Create `shaders/look_pastel.gdshader`.** Toned mid-grey paper; colour is laid on only where it differs from the paper by more than a threshold, with coverage broken by paper height.
- [ ] **0442 [P1 S] Chalk strokes.** Directional noise at 45° modulates coverage, so areas read as hatched strokes.
- [ ] **0443 [P2 S] Soft blended lights.** Highlights are smudged: blur values above 0.7 by 3 px.
- [ ] **0444 [P2 S] Dark accents.** Darkest 10% drawn as charcoal with high paper break-up.
- [ ] **0445 [P2 S] Stroke direction by region.** Water strokes follow `flow_screen_tex`; plants vertical; substrate horizontal.
- [ ] **0446 [P2 S] Dust.** A faint halo of colour around saturated shapes, as chalk dust spreads.
- [ ] **0447 [P3 S] Paper colours.** Grey, buff, slate blue, black. Black paper suits night tanks.
- [ ] **0448 [P3 S] Boil.** Stroke noise reseeds four times a second (off under reduced motion) for a hand-animated feel.
- [ ] **0449 [P3 S] Fixative preset.** Lower dust, sharper edges.
- [ ] **0450 [P3 S] Style rule and baseline.**

### 5.6 `storybook` — flat cel colour and clean line

- [x] **0451 [P1 M] Create `shaders/look_storybook.gdshader`.** Bilateral smooth, two-tone cel shading per region (lit and shadow), and a uniform 1.5-px dark-brown line from `sobel_luma`.
- [ ] **0452 [P1 S] Coloured shadows.** Shadow tone is the lit tone shifted 20° toward blue-violet and 25% darker.
- [ ] **0453 [P2 S] Line colour by region.** Lines on fauna take a darker version of the fill; lines on hardscape are brown; water has no line.
- [ ] **0454 [P2 S] Water as gradient plus shapes.** A smooth vertical gradient with a few large pale blobs moving with the flow.
- [ ] **0455 [P2 S] Sparkle shapes.** Reserved highlights become four-point star shapes at the brightest local maxima.
- [ ] **0456 [P2 S] Soft glow.** A wide low-strength glow around lit areas for a film-still feel.
- [ ] **0457 [P2 S] Film stock pairing.** The `ghibli` film stock pairs with this look in `RenderLook.BUNDLES`.
- [ ] **0458 [P3 S] Background paint.** The room region takes the gouache treatment (0411) while the tank stays cel-shaded.
- [ ] **0459 [P3 S] Line boil.** Optional ±0.5-px line wobble at 8 fps.
- [ ] **0460 [P3 S] Style rule and baseline.**

### 5.7 `cyanotype` — blueprint of a tank

- [x] **0461 [P1 M] Create `shaders/look_cyanotype.gdshader`.** Luma mapped to a Prussian-blue to paper-white ramp; edges drawn as pale lines.
- [ ] **0462 [P2 S] Botanical silhouettes.** Plants become white silhouettes with faint interior veins, as in a sun print.
- [ ] **0463 [P2 S] Fish as negatives.** Fauna pixels invert against the blue so fish are pale with dark eyes.
- [ ] **0464 [P2 S] Uneven coating.** Brush-stroke edges and darker pooling at the sheet border in the finish pass.
- [ ] **0465 [P2 S] Water stains.** The pigment field shows as pale tide marks.
- [ ] **0466 [P3 S] Measurement overlay.** Photo mode option: thin white dimension lines with the tank's size in litres from the vessel preset.
- [ ] **0467 [P3 S] Toning.** `tone` param: classic blue, tea-toned brown, or green.
- [ ] **0468 [P3 S] Specimen labels.** Photo mode option: species names in small serif capitals beside the three largest fish.
- [ ] **0469 [P3 S] Night.** Darker coating, stars of unexposed specks.
- [ ] **0470 [P3 S] Style rule and baseline.**

### 5.8 `lantern` — glowing night tank

- [x] **0471 [P1 M] Create `shaders/look_lantern.gdshader`.** Crush the room and non-emissive water to deep blue-black, then add a wide two-radius glow from bright and saturated pixels.
- [ ] **0472 [P1 S] Everything alive glows a little.** Fauna and plant weights add a soft halo in their own hue.
- [ ] **0473 [P2 S] Light trails.** Use `pigment_tex` negative stamps (0258) as luminous trails behind fish.
- [ ] **0474 [P2 S] Fireflies in the water.** Motes above a luma threshold bloom into small soft discs.
- [ ] **0475 [P2 S] Caustic lace.** Caustics render as thin bright threads with glow.
- [ ] **0476 [P2 S] Colour temperature.** Warm glow near the fixture, cool elsewhere.
- [ ] **0477 [P2 S] Works by day.** At noon the look still crushes ambient by 50%; note this in the description ("a tank lit from inside").
- [ ] **0478 [P3 S] Paper lantern frame.** Optional thin dark frame with paper texture outside the glass.
- [ ] **0479 [P3 S] Breathing.** Glow strength eases ±5% over 6 s (off under reduced motion).
- [ ] **0480 [P3 S] Style rule and baseline.**

### 5.9 `oil` — thick paint

- [x] **0481 [P1 M] Create `shaders/look_oil.gdshader`.** Anisotropic Kuwahara radius 4 with stroke direction from the gradient field, rich darks, saturated mids.
- [ ] **0482 [P1 S] Impasto relief.** In the finish pass, derive a height from stroke-direction noise and luma and shade it with a top-left light at 6%.
- [ ] **0483 [P2 S] Stroke size by region.** Large strokes for water and room, small for fauna.
- [ ] **0484 [P2 S] Canvas weave.** A fine crosshatch weave shows where paint is thin (dark, low-saturation areas).
- [ ] **0485 [P2 S] Water strokes follow the current.** Stroke direction in the water region comes from `flow_screen_tex`.
- [ ] **0486 [P2 S] Glazed darks.** Shadows are warm and transparent, not black.
- [ ] **0487 [P3 S] Palette-knife highlights.** The brightest 2% become flat, hard-edged slabs.
- [ ] **0488 [P3 S] Varnish.** A faint overall gloss highlight band in photo mode.
- [ ] **0489 [P3 S] Impressionist preset.** Shorter strokes, higher chroma, broken colour (alternate strokes shift hue ±10°).
- [ ] **0490 [P3 S] Style rule and baseline.**

### 5.10 Shared across looks

- [x] **0491 [P1 S] Lite fallback for each.** Every look in this section names a `_lite` variant or declares `supports_potato = false`.
- [ ] **0492 [P2 S] Cost probe row for each.** Run `dev/look_cost_probe.gd` and record each look.
- [ ] **0493 [P2 S] Colour-blind check.** Each look under `cvd_matrix` (0046) for deuteranopia: fish must still separate from water.
- [ ] **0494 [P2 S] Health reads in every look.** Capture each look with `health_grade` at 0.2 and 1.0 and confirm the difference is visible.
- [ ] **0495 [P2 S] Night reads in every look.** Capture each at `VISUAL_CAPTURE_DAY_PHASE=0.75`.
- [ ] **0496 [P2 S] UI contrast.** HUD chips and toasts stay legible over each look's brightest frame; adjust `PanelTheme.HUD_BG` alpha per look if needed.
- [ ] **0497 [P3 S] Look descriptions.** One sentence each in the Look tab, written for a player, localized.
- [ ] **0498 [P3 S] Random look button.** A dice chip in the Look tab picks a look and preset.
- [ ] **0499 [P3 S] Look of the day.** Optional: the menu's featured tank card shows a different look each calendar day.
- [ ] **0500 [P3 S] Contact sheet for the store.** `tools/look_contact_sheet.py` output of all looks on one tank, saved under `marketing/`.

## 06 · Pixel-look options (0501–0600)

The pixel look keeps its contract. These items give the player more ways to shape it and expose controls that already exist in `palette_quantize.gdshader` and have no setting.

**Verify:** pixel capture before and after; for a new option at its default, `metrics.txt` must match.

### 6.1 Expose what the shader already has

- [x] **0501 [P1 S] `quantize_vibrance`.** Add `TankConfig.quantize_vibrance` (default 0.5, saved under `render/`), push it in `_apply_render_config`, and add a "Vibrance" slider to the Color tab of `render_panel.gd`.
- [x] **0502 [P1 S] `quantize_chroma_weight`.** Same treatment (default 5): "Hue keeping". Low values favour value matching, high values favour hue.
- [x] **0503 [P1 S] `bank_soft_penalty`.** Same treatment (default 0.01): "Palette bank strictness", in an Advanced fold.
- [x] **0504 [P1 S] `tint_water_keep`.** Same treatment (default 0.6): "Keep water colour at dusk".
- [x] **0505 [P1 S] `outline_subject_bias` and `dither_substrate_coarse`.** `main.gd` hardcodes 0.92 and 0.35. Move both to `TankConfig` fields with those defaults and add sliders.
- [x] **0506 [P1 M] Make `integer_upscale` do something.** `TankConfig.integer_upscale` is saved and shown but `main.gd` ignores it. In `_apply_display_layout`, when it is on, size `Display` to the largest whole multiple of the internal resolution and centre it with a border.
- [x] **0507 [P2 S] `dither_cell_scale`.** Expose as "Dither size" with steps 1, 2, 3.
- [ ] **0508 [P2 S] `highlight_rolloff`.** Expose as "Highlight softness".
- [x] **0509 [P2 S] `room_dither_scale`.** Already a config var; add the missing slider if the panel lacks one.
- [ ] **0510 [P2 S] Ledger coverage.** Add every newly exposed uniform to the `ShaderUniformLedger` checks so a typo fails a smoke.

### 6.2 Dither patterns

- [x] **0511 [P1 M] Pattern selector.** Add `uniform int dither_pattern` to `palette_quantize.gdshader`: 0 current Bayer/IGN mix, 1 Bayer 2×2, 2 Bayer 8×8, 3 clustered dot, 4 horizontal line, 5 diagonal hatch, 6 checker. `TankConfig.dither_pattern` and a dropdown.
- [x] **0512 [P2 S] Halftone dots.** Pattern 7: round dots on a 45° grid sized by the dither fraction, for a comic-print feel.
- [ ] **0513 [P2 S] Pattern per region.** `dither_pattern_water`, `_substrate`, `_room` override the global pattern in their regions (water: lines; substrate: clustered; room: Bayer).
- [ ] **0514 [P2 S] Dither follows the flow.** Optional: in the water region, offset the line pattern's phase by `flow_screen_tex` so dither bands lean with the current. Needs 0205; default off.
- [x] **0515 [P2 S] Dither only in gradients.** `dither_gradient_only`: suppress dither where the two nearest palette colours are closer than a threshold to the source, so flats stay flat.
- [ ] **0516 [P2 S] Ordered dither stability.** Confirm `dither_world_lock` keeps patterns fixed on the substrate while the camera pans; fix swimming if seen.
- [ ] **0517 [P3 S] Pattern rotation.** `dither_angle` for line and hatch patterns.
- [x] **0518 [P3 S] Stipple.** Pattern 8: blue-noise threshold with a larger cell, for a pointillist pixel look.
- [x] **0519 [P3 S] No dither on fauna toggle.** `dither_fauna` 0–1 scales dither inside the fauna region; default keeps current behaviour.
- [ ] **0520 [P3 S] Pattern preview chips.** Each dropdown entry shows a 16×16 sample of the pattern.

### 6.3 Palettes

- [ ] **0521 [P1 S] Palette size option.** `palette_size` already exists as a uniform. Offer 8, 16, 32 and 48 by building reduced palettes from the 48 with `shaders-godot/make_palette.py` (keep ramps, drop steps), saved as PNGs beside the biotope palettes.
- [ ] **0522 [P1 M] Player palettes.** Load `user://palettes/*.hex` (one hex per line, up to 64) into palette textures the way `_biotope_palette_textures` are built; list them in the Color tab. Night variant is derived with `AestheticsRuntime.night_palette_color`.
- [ ] **0523 [P2 S] Twelve built-in classic palettes.** Ship twelve small palettes authored for this game (4 to 16 colours) under `assets/palettes/`: e.g. pond-green 4-tone, sepia 8, sunset 12, deep-sea 16. Author them in-house; do not copy third-party palettes without a licence check.
- [ ] **0524 [P2 S] Palette cross-fade.** When the palette changes, blend `palette_tex` lookups for 0.5 s using the existing `palette_tex_night` / `palette_night_blend` mechanism.
- [ ] **0525 [P2 S] Palette inspector upgrade.** `palette_inspector.gd` shows which palette entries the current frame uses and how often.
- [ ] **0526 [P2 S] Ramp-aware snapping.** Add a ramp-id row to palette PNGs so `snap_to_palette` prefers staying on one ramp across a gradient.
- [ ] **0527 [P3 S] Hue-shifted shadows.** Option to remap the darkest two steps of each ramp 15° toward blue in the built palettes.
- [ ] **0528 [P3 S] Seasonal palettes.** Four small hue rotations of the planted palette selected by `seasonal_palette_shift`.
- [ ] **0529 [P3 S] Palette from a photo.** Photo mode: "Make palette from this frame" runs median cut on the capture and saves a `.hex`.
- [ ] **0530 [P3 S] Palette share.** Palette name included in `TankShare` codes; unknown names fall back to the biotope palette.

### 6.4 Grid and scaling

- [x] **0531 [P1 S] Resolution presets by name.** `FIDELITY_PRESETS` gains "Game Boy" 160×144, "Handheld" 240×160, "320×180", "480×270" beside the existing tiers.
- [ ] **0532 [P2 S] Sharp-bilinear upscale.** Optional `upscale_mode = sharp`: a `Display` shader that is nearest inside pixels and linear only across pixel borders, removing shimmer at non-integer scales.
- [x] **0533 [P2 S] Pixel aspect.** `pixel_aspect` 1.0 or 1.2 (CRT-wide pixels), applied in `_apply_display_layout`.
- [ ] **0534 [P2 S] Camera pixel snap.** `CameraController.pixel_snap_eye` exists; confirm it is active in the pixel look during slow auto-orbit and fix edge crawl if not.
- [x] **0535 [P2 S] Letterbox colour.** The border around an integer-scaled image uses the palette's darkest colour, or a bezel (0556).
- [ ] **0536 [P2 S] Sub-pixel fish.** Fish under 6 px tall get a 1-px minimum eye and a guaranteed 2-colour body via a small boost to `creature_outline_strength` at distance.
- [ ] **0537 [P3 S] Dynamic resolution steps.** When adaptive quality lowers resolution, step only between sizes that divide the window evenly.
- [ ] **0538 [P3 S] Pixel grid overlay.** Photo-mode toggle drawing faint grid lines at 4× and above.
- [ ] **0539 [P3 S] Chunky mode.** A one-click "Chunky" preset: 192×108, outline 0.5, dither 0.4, 16 colours.
- [ ] **0540 [P3 S] Hi-bit mode.** A one-click "Hi-bit" preset: 640×360, outline 0.2, dither 0.8, 48 colours.

### 6.5 Outlines

- [ ] **0541 [P1 S] Coloured outlines.** `outline_color_mode`: 0 current, 1 darker shade of the neighbouring fill (two palette steps down the same ramp), 2 fixed ink colour.
- [ ] **0542 [P2 S] Selective outlining.** `outline_selout`: lighten the outline where it faces the light (top-left), darken where it faces away.
- [ ] **0543 [P2 S] Outline only on the outside.** Suppress interior lines inside one fish; keep the silhouette. Use the fauna weight on both sides of the edge.
- [ ] **0544 [P2 S] Plant outlines.** `plant_outline_strength` separate from `outline_strength`, default 0.
- [ ] **0545 [P2 S] Hardscape outlines.** `hardscape_outline_strength`, default 0; gives stone a drawn look at 0.3.
- [ ] **0546 [P2 S] Outline thickness.** 1 or 2 internal px, chosen by `outline_px`.
- [ ] **0547 [P3 S] Drop shadow outline.** Offset the outline one pixel down-right for a sticker feel.
- [ ] **0548 [P3 S] Glow outline at night.** Bioluminescent fish get a 1-px outline in their glow colour at night.
- [ ] **0549 [P3 S] Outline fade with depth cue.** Reduce outline strength by the water weight around the subject (hazier means farther).
- [ ] **0550 [P3 S] Outline debug.** A debug toggle that shows only outlines.

### 6.6 Display emulation

- [ ] **0551 [P2 S] Name the CRT modes.** `crt_mode` 0/1/2 get labels in the panel and a description each.
- [ ] **0552 [P2 M] Aperture grille.** `crt_mode = 3`: vertical RGB stripes at window resolution in a `Display` finish shader for the pixel look, with brightness compensation.
- [ ] **0553 [P2 S] Slot mask.** `crt_mode = 4`: staggered slot mask.
- [ ] **0554 [P2 S] Curvature.** `crt_curve` 0–1 barrel-distorts the image in the finish shader with rounded corners.
- [ ] **0555 [P2 S] Phosphor bloom.** A small horizontal glow on bright pixels in the finish shader.
- [ ] **0556 [P2 S] Bezel.** Optional drawn bezel around the image (flat colour and inner shadow), filling integer-scale borders.
- [ ] **0557 [P3 S] LCD grid.** `display_mode = lcd`: a dark grid between pixels and slight sub-pixel colour separation.
- [ ] **0558 [P3 S] Handheld ghosting.** With the `handheld` duotone ramp, blend 30% of the previous frame for slow-LCD trails (off under reduced motion).
- [ ] **0559 [P3 S] E-ink.** `display_mode = eink`: 1-bit or 4-grey, paper texture, no motion blur, a brief full-frame flash on big changes disabled by default.
- [ ] **0560 [P3 S] Scanline strength by scale.** Scanlines auto-disable below 3× scale where they alias.

### 6.7 Pixel lighting

- [ ] **0561 [P2 S] Banded water depth.** `depth_fog_bands` and `depth_fog_band_count` exist in `water.gdshader`. Add a config field and a slider so the player chooses 0 (smooth, dithered) to 5 bands.
- [ ] **0562 [P2 S] Pixel caustics.** Option to threshold caustics to on/off before quantize so they form crisp 1-px lines.
- [ ] **0563 [P2 S] Sparkle pixels.** Single-pixel glints on wet surfaces, modelled on `AquariumVisuals._maybe_glass_sparkle`, limited to 1 px and 2 frames.
- [ ] **0564 [P2 S] God-ray posterize.** `beam_posterize` exists on `god_ray.gdshader`; expose it as "Ray bands".
- [ ] **0565 [P2 S] Night palette strength.** A slider scaling `palette_night_blend` so nights can be bluer or closer to day.
- [ ] **0566 [P3 S] Selective glow amount.** `selective_glow_strength` exists; confirm it has a slider and add one if not.
- [ ] **0567 [P3 S] Bloom threshold.** Same for `pp_bloom_threshold` and `pp_bloom_strength`.
- [ ] **0568 [P3 S] Vignette shape.** `pp_vignette_falloff` slider and a "letterbox vignette" option (top and bottom only).
- [ ] **0569 [P3 S] Film grain size.** `film_grain_strength` gains a size control (1 or 2 px).
- [ ] **0570 [P3 S] Dither in shadows only.** Option that fades dither out above mid luma.

### 6.8 Motion in the pixel look

- [ ] **0571 [P2 S] Temporal dither stability.** Confirm IGN noise is not animated per frame in the default pixel look; if it is, add `dither_animate` (default off).
- [ ] **0572 [P2 S] Fish sub-pixel shimmer.** Probe small fish at 320×180 with `dev/swimming_capture.tscn`; if silhouettes pop between frames, snap fish render positions to the pixel grid when slower than 1 px per frame.
- [ ] **0573 [P2 S] Ripple rings on the grid.** Surface ripple ring width is clamped to at least 1 internal pixel.
- [ ] **0574 [P2 S] Bubble minimum size.** Bubbles under 1 px are culled or clamped to 1 px.
- [ ] **0575 [P2 S] Plant sway quantization.** Check that sway does not make single-pixel leaves flicker; add a small hysteresis in `foliage.gdshader` vertex snapping if it does.
- [ ] **0576 [P3 S] 12-fps option.** `pixel_anim_fps`: update the post frame at 12 or 15 fps for a stepped-animation feel while the sim runs normally.
- [ ] **0577 [P3 S] Palette cycling water.** Optional classic effect: rotate three water palette entries on a 0.4 s timer.
- [ ] **0578 [P3 S] Caustic frame rate.** Step caustic animation at 8 fps in the pixel look for a sprite-sheet feel (option).
- [ ] **0579 [P3 S] Screen-shake grid snap.** Any camera kick moves in whole internal pixels.
- [ ] **0580 [P3 S] Motion check clip.** A 3-second `dev/look_clip.gd` of the pixel look per preset for flicker review.

### 6.9 Named pixel presets

- [ ] **0581 [P1 S] Pixel style presets.** `RenderLook.PIXEL_STYLES`: bundles of resolution, palette size, dither pattern, outline and display mode. Shown as cards under the pixel look.
- [ ] **0582 [P2 S] "Pocket".** 160×144, 4 tones (`handheld` duotone), Bayer 2×2, LCD grid.
- [ ] **0583 [P2 S] "Sixteen-bit".** 320×180, 32 colours, Bayer 4×4, coloured outlines.
- [ ] **0584 [P2 S] "Arcade".** 384×216, 48 colours, aperture grille, curvature 0.15, phosphor bloom.
- [ ] **0585 [P2 S] "Monochrome".** 512×342 feel at the nearest 16:9 size, 1-bit, clustered dot, e-ink finish.
- [ ] **0586 [P2 S] "Soft pixel".** 480×270, 48 colours, dither 0.3, no outline, sharp-bilinear.
- [ ] **0587 [P2 S] "Print".** Halftone dots, 8 colours, paper finish from `paper.gdshaderinc`.
- [ ] **0588 [P3 S] "Night market".** 320×180, night-biased palette, selective glow high, scanlines.
- [ ] **0589 [P3 S] "Diorama".** 640×360, hardscape outline 0.3, vignette strong, no dither on fauna.
- [ ] **0590 [P3 S] Preset thumbnails.** Rendered like look thumbnails (0035).

### 6.10 Guardrails

- [ ] **0591 [P1 S] Defaults unchanged.** A smoke asserts every new `TankConfig` field in this section defaults to the value that reproduces today's frame.
- [ ] **0592 [P1 S] Potato parity.** Options not supported by `palette_quantize_potato.gdshader` are disabled in the panel on tier 2.
- [ ] **0593 [P2 S] Palette-count contract.** With `palette_lock` at 1.0, any preset still yields at most `palette_size` colours; assert through `frame_metrics.gd` on a capture.
- [ ] **0594 [P2 S] Style guide update.** Section 3 (dither) and section 5 (outlines) list the new options and which are on by default.
- [ ] **0595 [P2 S] Settings search.** New rows carry keywords so the settings search finds "CRT", "dither", "palette".
- [ ] **0596 [P2 S] Reset to classic.** One button restores the default pixel look.
- [ ] **0597 [P3 S] Share code.** Pixel style id travels in share codes.
- [ ] **0598 [P3 S] Localize.** Labels for every new option in `strings.csv`.
- [ ] **0599 [P3 S] Cost.** Record finish-shader cost for aperture grille and curvature.
- [ ] **0600 [P3 S] Contact sheet.** All pixel presets on one tank under `output/`.
