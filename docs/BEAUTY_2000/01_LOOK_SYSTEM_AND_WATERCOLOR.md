# BEAUTY 2000 · Volume 01 — look system and the watercolor look (0001–0200)

Rules, format and guards: [README.md](README.md).

## 01 · Look system (0001–0100)

**Verify:** `scripts/run_smokes.sh --include look`, `dev/shader_check.gd`, then a pixel-look capture whose `metrics.txt` matches the pre-change baseline.

### 1.1 Registry and config

- [x] **0001 [P1 S] Add the look registry.** Create `scripts/render_look.gd` (`class_name RenderLook`) with `const LOOKS: Dictionary` keyed by id. First entries `pixel` and `watercolor`, each with `label`, `pass_shader`, `finish_shader`, `filter`, `palette_policy`. Run the editor rescan so the class resolves headless.
- [x] **0002 [P1 S] Persist the chosen look.** Add `var render_look: String = "pixel"` to `tank_config.gd`, saved under `render/look`. Unknown ids load as `pixel`.
- [x] **0003 [P1 S] Per-look parameter store.** Add `render_look_params: Dictionary` (look id → {uniform → value}) to `TankConfig`, saved under section `look.<id>`. `RenderLook.param(id, key)` falls back to the registry default.
- [x] **0004 [P1 S] Declare each look's uniforms as data.** Give every `LOOKS` entry a `params` array of `{key, label, min, max, default, step}` so the panel and the uniform push are generated from it.
- [ ] **0005 [P1 S] Palette policy field.** `palette_policy` is `locked` (48 colours, pixel), `limited` (N pigments) or `free`. `frame_metrics.gd` and the `palette_count_debug` stripe read `RenderLook.palette_policy(id)` before flagging excess colours.
- [ ] **0006 [P2 S] Filter policy field.** `filter` is `nearest` or `linear`; pixel keeps `nearest`. Nothing outside `RenderLook` hardcodes a filter for `PostDisplay` or `Display`.
- [ ] **0007 [P2 S] Resolution policy field.** `RenderLook.min_internal_size(id)` names the smallest tier a look accepts (`watercolor`: 512×288). `_apply_render_config` clamps to it.
- [ ] **0008 [P2 S] Capability flags.** Add `uses_pigment_field`, `uses_finish_pass`, `supports_potato` per look. `main.gd` builds only what the active look asks for.
- [ ] **0009 [P2 S] One place to change looks.** `RenderLook.apply(id)` sets `TankConfig.render_look`, saves, and emits `look_changed(id)`; `main.gd` and `render_panel.gd` react to the signal.
- [ ] **0010 [P3 S] Look ids are wire format.** Note in `render_look.gd` that ids are saved to disk and to share codes. A rename needs an entry in `RenderLook.MIGRATIONS`.

### 1.2 Post chain plumbing

- [x] **0011 [P1 M] Swap the post shader by look.** In `main.gd` `_apply_render_config`, replace the potato/full choice with `RenderLook.pass_shader_for(look, tier)`. `pixel` returns today's `_QuantizeShader` / `_QuantizePotatoShader` unchanged.
- [x] **0012 [P1 S] One material per look.** Keep `_look_materials: Dictionary` in `main.gd` and swap `PostDisplay.material` on look change, so each look's uniforms survive a round trip.
- [x] **0013 [P1 M] Add the finish pass.** Give `Display` an optional `ShaderMaterial` from `RenderLook.finish_shader_for(look)` that runs at window resolution after the upscale. `pixel` leaves it null.
- [x] **0014 [P1 S] Apply the filter policy.** `_ensure_post_pipeline` and `_apply_display_layout` set `texture_filter` on `PostDisplay` and `Display` from `RenderLook.filter(look)` instead of the hardcoded `TEXTURE_FILTER_NEAREST`.
- [x] **0015 [P1 S] Route uniform pushes by look.** Split the quantize block of `_apply_render_config` into `_push_pixel_uniforms(sm, cfg)` and `_push_look_uniforms(sm, look)`, which walks the registry `params`. Both write through `ShaderUniformLedger.write`.
- [x] **0016 [P1 S] Guard the per-frame tint path.** `_update_palette_tod_tint` writes `palette_tint`, `palette_night_blend`, vignette and bloom every frame. Skip any uniform the active look does not declare (`RenderLook.has_param`).
- [x] **0017 [P2 S] Common uniform contract.** Every look pass shader declares `internal_resolution`, `palette_tint`, `health_grade`, `seasonal_warmth` and `look_time`. `main.gd` pushes these five to any look.
- [ ] **0018 [P2 S] A clock for looks.** Push `look_time` from the sim clock scaled by `AccessibilityRuntime.motion_scale()`, so paper boil and pigment drift stop with a paused tank and slow under reduced motion.
- [ ] **0019 [P2 S] Window size for finish passes.** Push `display_resolution` (window pixels) to the finish material in `_apply_display_layout`, so paper grain is defined per screen pixel.
- [ ] **0020 [P2 S] Pause costs nothing.** Any new look SubViewport (pigment, flow screen) follows the `UPDATE_ALWAYS` / `UPDATE_DISABLED` switch in `_sync_viewport_update_mode`.

### 1.3 Shared shader includes

- [x] **0021 [P1 S] Extract the region classifier.** Move `classify_bank` and the `water_like / glass_like / plant_like / fauna_like / room_like` math out of `palette_quantize.gdshader` into `shaders/region_classify.gdshaderinc` as `region_weights(vec3 src, float luma, float sat)`. The pixel shader includes it with no output change.
- [ ] **0022 [P1 S] Prove the extraction changed nothing.** Capture `valli_jungle` at midday before and after 0021 with `scripts/dev_run.sh` + `dev/visual_capture.tscn`. The `metrics.txt` lines must match to printed precision; the only allowed image difference is particle phase.
- [x] **0023 [P1 S] Add `shaders/look_common.gdshaderinc`.** `luma_of`, `hash21`, `value_noise`, `fbm4`, `sobel_luma(sampler2D, uv, px)`, `rgb_to_hsv`, `hsv_to_rgb`. No uniforms.
- [ ] **0024 [P2 S] Share the palette lookup.** Move `palette_color`, `pal_dist`, `pal_dist_w` and `snap_to_palette` into `shaders/palette_lookup.gdshaderinc` so limited-palette looks reuse the hue-keeping distance.
- [x] **0025 [P2 S] Paper include.** `shaders/paper.gdshaderinc` with `paper_height(vec2 px, float scale)` (two fbm octaves plus sparse fibres) and `paper_normal`. Used by watercolor, ink and pastel finish passes.
- [ ] **0026 [P2 S] Glow include.** Move the HDR shoulder and `selective_glow` math into `shaders/post_glow.gdshaderinc` so other looks keep the night burn-through behaviour.
- [ ] **0027 [P2 S] Vignette include.** One `vignette(uv, strength, falloff)` in `look_common.gdshaderinc`, centred at `vec2(0.5, 0.46)` as today. Every look reads `pp_vignette_*`.
- [ ] **0028 [P2 S] Health grade include.** Move the stress contrast-collapse block into `shaders/health_grade.gdshaderinc`, so a sick tank reads as sick in every look.
- [ ] **0029 [P3 S] Kernel helpers.** Add `blur9`, `blur13_h`, `blur13_v` and `bilateral5` to `look_common.gdshaderinc`, each taking `internal_resolution`.
- [ ] **0030 [P3 S] Shader check covers looks.** `dev/shader_check.gd` already loads every `.gdshader`. Confirm it fails on a deliberately broken `#include` in a look shader, then add it to `AGENTS.md` beside `compile_check.gd` as the check to run after any shader edit.

### 1.4 Render panel

- [x] **0031 [P1 M] Add a Look tab to `render_panel.gd`.** First tab. One card per `RenderLook.LOOKS` entry with label and a one-line description; selecting calls `RenderLook.apply`.
- [x] **0032 [P1 S] Generate the parameter sliders.** Under the cards, build one `PanelTheme.add_slider_row` per `params` entry of the active look. Values write to `TankConfig.render_look_params` and push live through a new `_push_live_look_param`.
- [ ] **0033 [P2 S] Disable pixel-only rows under other looks.** Dither, bank lock, palette lock, CRT, integer upscale and pixel purity grey out with the hint "Pixel look only".
- [ ] **0034 [P2 S] Reset per look.** A ghost button clears `render_look_params[look]`.
- [ ] **0035 [P2 M] Look thumbnails.** On panel open, run each look's pass shader over a 160×90 copy of the SubViewport texture in a throwaway SubViewport and show the result on its card.
- [ ] **0036 [P2 S] Keyboard cycle.** Bind `L` (and an entry in `controller_menu.gd`) to cycle looks, with a `ToastStack` toast naming the look.
- [ ] **0037 [P3 S] Compare hold.** Holding `\` shows the pixel look while pressed; release restores the chosen look without saving.
- [ ] **0038 [P3 S] Split compare.** A dev toggle draws the left half in `pixel` and the right half in the active look.
- [ ] **0039 [P3 S] Show cost.** Each card carries a cost dot (light, medium, heavy) from a `cost` registry field.
- [ ] **0040 [P3 S] Localize look names.** Add every look label and description to `assets/i18n/strings.csv`; check under the `qps` pseudolocale.

### 1.5 Persistence, bundles, share

- [ ] **0041 [P1 S] Save per tank.** `render/look` and `look.<id>` live in `user://tanks/<slot>/config.cfg`. A new tank inherits the last look used.
- [ ] **0042 [P2 S] Share codes carry the look.** Add `render_look` to `TankShare.SHARED_KEYS`. A code with an unknown look imports as `pixel`.
- [ ] **0043 [P2 S] Look bundles.** `RenderLook.BUNDLES`, e.g. `watercolor_morning` = watercolor + lighting preset `sunny` + film stock `dawn`. One click applies all three.
- [ ] **0044 [P2 S] Film stocks stay separate.** `TankConfig.apply_film_stock` writes material grade only. Capture each of the six stocks under `watercolor` and record any that fail in the registry.
- [ ] **0045 [P2 S] Duotone under looks.** `duotone_mode` applies only when `palette_policy != "free"`. The Color tab says why it is disabled.
- [ ] **0046 [P2 S] Colour-blind remap under looks.** For `free` looks, pass a `cvd_matrix` uniform built from the same data as `AestheticsRuntime.remap_palette_hexes`, applied to the whole frame.
- [ ] **0047 [P3 S] Photo mode has its own look.** Add `photo_look` (default: live look), so a player can frame in pixel and shoot in watercolor.
- [ ] **0048 [P3 S] First launch stays pixel.** `AestheticsRuntime.apply_first_launch_defaults` sets `render_look = "pixel"` explicitly.
- [ ] **0049 [P3 S] Menu thumbnails record their look.** `tank_menu.gd` stores the look id beside each card thumbnail and regenerates a stale one.
- [ ] **0050 [P3 S] Config round-trip.** Extend the config save/load smoke to cover `render_look` and one look param.

### 1.6 Tiers and cost

- [ ] **0051 [P1 S] Tier variants per look.** `RenderLook.pass_shader_for(look, tier)` may return a `_lite` shader. A look without one falls back to pixel potato on tier 2 and the panel says so.
- [ ] **0052 [P1 S] Adaptive quality knows looks.** In `_apply_adaptive_shader_cost`: step 1 drops the finish pass, step 2 switches to the lite shader, step 3 falls back to pixel potato. Recovery restores in reverse.
- [ ] **0053 [P1 S] Battery saver forces lite.** `_apply_battery_saver_visuals` selects the lite variant and turns the pigment field off.
- [x] **0054 [P2 S] Measure every look.** `dev/look_cost_probe.gd` boots the main scene through `scripts/dev_run.sh`, cycles looks, and prints median frame ms per look at 512×288 and 1024×576.
- [x] **0055 [P2 S] Budget line.** Record the probe numbers in `docs/MOTION_BUDGET.md` under a new "Looks" table. Set the pass and finish ceilings from the first measured run and note the machine.
- [ ] **0056 [P2 S] No extra 3D renders.** A smoke asserts that selecting any look adds no `Camera3D` and no SubViewport that draws `World`.
- [ ] **0057 [P2 S] Tap budget.** Each look shader's header comment states its worst-case texture taps per pixel. Lite variants stay under 12.
- [ ] **0058 [P2 S] macOS path.** Check each look on Metal with `msaa_3d` off, which `_apply_render_config` forces on macOS.
- [ ] **0059 [P3 S] Platform field.** Add `platforms` to the registry. A look that needs a `sampler3D` in a canvas shader is disabled where the spike in 0201 fails.
- [ ] **0060 [P3 S] Mobile default.** Mobile stays `pixel`; `watercolor` lite is offered only on `device_tier == "high"`.

### 1.7 Capture and baselines

- [x] **0061 [P1 S] `VISUAL_CAPTURE_LOOK` for captures.** `dev/visual_capture.gd` reads `VISUAL_CAPTURE_LOOK` (default `pixel`) beside its other `VISUAL_CAPTURE_*` overrides and applies the look before the settle wait. Record the look id in `metrics.txt`.
- [x] **0062 [P1 S] Baselines per look.** `scripts/visual_baseline_matrix.sh` gains `VISUAL_BASELINE_LOOKS="pixel,watercolor"` and writes `output/visual_baselines/<stamp>/<look>/<scenario>/<day|night>/{fit,close}.png`; `meta.json` records the look.
- [ ] **0063 [P2 S] `look=` for the inspector.** `dev/inspect.gd` parses user args (`hide=`, `settle=`); add `look=<id>`.
- [ ] **0064 [P2 S] Contact sheet.** `tools/look_contact_sheet.py` tiles one scenario across all looks into a single PNG under `output/`.
- [ ] **0065 [P2 S] Three-stage dump.** `smoke_capture_frame.gd` already dumps raw SubViewport and post Display. Add the finish-pass output when one is active.
- [ ] **0066 [P2 S] Motion clips.** `dev/look_clip.gd` (modelled on `dev/motion_clip.gd`, but driving `main.tscn`) writes 90 PNG frames of a look so boil, flow and shimmer can be judged moving; `tools/motion_clip_compose.py gif` assembles them.
- [ ] **0067 [P3 S] Histogram report.** Extend `frame_metrics.gd` with a per-look value histogram and mean saturation, printed with captures.
- [ ] **0068 [P3 S] Diff tool.** `tools/look_diff.py a.png b.png` prints mean absolute difference and writes a heatmap.
- [ ] **0069 [P3 S] Frozen determinism.** With `capture_mode` on and `look_time` pinned by a `VISUAL_CAPTURE_LOOK_TIME` override, two captures of one look produce matching `metrics.txt`.
- [ ] **0070 [P3 S] Document it.** Add a "Looking at a look" entry to `AGENTS.md` naming these commands.

### 1.8 Smokes and contracts

- [x] **0071 [P1 S] `smoke_render_look_registry.gd`.** With `TestSupport.Suite`: every look has a label, shader paths that load, a valid `filter` and `palette_policy`, and params with min < max and the default inside.
- [x] **0072 [P1 S] `smoke_look_shader_contract.gd`.** Every look pass shader declares the five common uniforms from 0017.
- [x] **0073 [P1 S] Pixel unchanged.** A smoke asserts `RenderLook.pass_shader_for("pixel", 0)` is `palette_quantize.gdshader` and `finish_shader_for("pixel")` is null.
- [ ] **0074 [P2 S] Fallbacks.** Unknown id, missing shader, and tier 2 without a lite shader each resolve to a shader that loads.
- [ ] **0075 [P2 S] Persistence.** Set look and a param, `save_to_disk`, reload, compare.
- [ ] **0076 [P2 S] Share code.** Round-trip a code with `render_look = "watercolor"`.
- [ ] **0077 [P2 S] Panel.** `smoke_render_panel_tabs.gd` expects the Look tab first and one card per registry entry.
- [ ] **0078 [P2 S] Reduced motion.** With `reduced_motion` on, the pushed `look_time` advances at 0.25× or less.
- [ ] **0079 [P3 S] Palette policy.** `AestheticsRuntime.palette_lock_contract()` applies only when the policy is `locked`; update `smoke_aesthetics.gd`.
- [ ] **0080 [P3 S] Warning-free.** `./scripts/check_warnings.sh` stays at zero after each new script.

### 1.9 Style guide and docs

- [x] **0081 [P1 S] Scope the style guide.** In `style-guide/STYLE_GUIDE.md`, mark sections 1–8 as the pixel look and add a short "Looks" preface: the Don'ts bind the pixel look, and every other look has its own rule block.
- [x] **0082 [P1 S] Watercolor rule block.** Add section 9: paper is the lightest value, pigment only darkens, a wash is soft inside and dark at its edge, there is no pure black, highlights are unpainted paper.
- [x] **0083 [P2 S] Register this backlog.** Add `BEAUTY_2000/README.md` to `docs/INDEX.md` under "Mega campaigns".
- [ ] **0084 [P2 S] Architecture note.** Add a "Looks" subsection to `docs/ARCHITECTURE.md` with the pass order and the two side viewports.
- [ ] **0085 [P2 S] Shader table.** Add each new shader and include to the shader table in `docs/ARCHITECTURE.md` with its uniforms.
- [ ] **0086 [P2 S] README row.** After three looks ship, add a one-row contact sheet to `README.md`.
- [ ] **0087 [P3 S] Store page.** One sentence and one screenshot slot for looks in `steam/store/STORE_PAGE.md`.
- [ ] **0088 [P3 S] Changelog.** Each shipped look gets a `CHANGELOG.md` line naming its id.
- [ ] **0089 [P3 S] Modding note.** Sketch in `data-schemas/` how a look could be declared as JSON later. Do not build it.
- [ ] **0090 [P3 S] Glossary.** Add wash, glaze, granulation, wet edge, backrun and boil to the end of the style guide, so items and code comments use the same words.

### 1.10 Transitions and photo

- [ ] **0091 [P2 M] Cross-fade between looks.** On look change, keep the old frame on a second full-rect `TextureRect` above `Display` and fade it over 0.6 s (`TRANS_SINE`). Skip under reduced motion.
- [ ] **0092 [P2 S] Painted-in transition.** For painterly looks the reveal mask is a paper-noise threshold sweeping left to right, so the new look appears to be brushed on.
- [ ] **0093 [P2 S] Photo flash respects the look.** `_play_photo_flash` uses the paper colour for `free` looks.
- [ ] **0094 [P2 S] Postcards name the look.** `TankShare.add_caption_strip` appends the look label; the `.txt` sidecar records id and params.
- [ ] **0095 [P2 S] Caption strip matches.** Under watercolor the strip is paper-coloured with `PanelTheme.FONT_SERIF_ITALIC` and a deckled top edge.
- [ ] **0096 [P3 S] Signature shot per look.** `AestheticsRuntime.SIGNATURE_SHOT` gains a per-look override map, so Shift+F12 picks lighting that suits each look.
- [ ] **0097 [P3 S] Timelapse records the look.** `_toggle_timelapse` frames are taken after the finish pass.
- [ ] **0098 [P3 S] Screensaver rotation.** Optional and off by default: the idle tour changes look every N minutes with the cross-fade.
- [ ] **0099 [P3 S] Menu placeholder hint.** `tank_preview.gdshader` gets a `look_id` uniform: flat wash for watercolor, dithered for pixel.
- [ ] **0100 [P3 S] Look-change sound.** `AmbientAudio.play_aquarium_event("look_change")`: a soft brush-noise burst for painterly looks, the existing plink for pixel.

## 02 · Watercolor look: wash, paper, edges, pigment (0101–0200)

**Verify:** `VISUAL_CAPTURE_LOOK=watercolor scripts/dev_run.sh --path shaders-godot/godot-project res://dev/visual_capture.tscn` on `valli_jungle`, `blackwater_biotope` and `reef` at `VISUAL_CAPTURE_DAY_PHASE` 0.25 and 0.75; look at the PNGs.

### 2.1 Wash pass skeleton

- [x] **0101 [P1 M] Create `shaders/look_watercolor.gdshader`.** `canvas_item`, `unshaded`. Reads `TEXTURE`, applies `palette_tint` with the same `tint_water_keep` logic as the pixel pass, blurs with `blur9`, multiplies by `paper_tint`. Register it as `LOOKS.watercolor.pass_shader`.
- [x] **0102 [P1 S] Linear filter for the wash.** Set the watercolor `filter` to `linear`. At 512×288 no stair-stepped upscale remains.
- [x] **0103 [P1 S] Work in pigment density.** Convert to density `d = -log(max(rgb, 0.02))`, smooth and darken `d`, convert back with `exp(-d)`. Overlapping darks then deepen like glazes.
- [x] **0104 [P1 S] Paper is the white point.** Output `paper_tint * exp(-d * pigment_load)`. `pigment_load = 0` gives blank paper. Default `paper_tint = vec3(0.965, 0.945, 0.905)`.
- [ ] **0105 [P1 S] Use the region weights.** Include `region_classify.gdshaderinc`. Add a `region_debug` uniform that paints water, plant and fauna weights into R, G, B for tuning.
- [ ] **0106 [P2 S] Keep the health grade.** Include `health_grade.gdshaderinc` before the density conversion, so a sick tank goes grey-green and overworked.
- [ ] **0107 [P2 S] Seasonal warmth as paper.** Apply `seasonal_warmth` as a shift of `paper_tint`.
- [x] **0108 [P2 S] Lite variant.** `look_watercolor_lite.gdshader`: 5-tap blur, paper tint, no bleed, no pigment field.
- [ ] **0109 [P2 S] Defaults in the registry.** Mirror each shader default in `LOOKS.watercolor.params` so reset works and 0071 covers them.
- [ ] **0110 [P2 S] First baseline.** Capture planted, blackwater and reef at noon with the skeleton. Put the contact sheet path in the commit message.

### 2.2 Flat washes

- [x] **0111 [P1 M] Four-sector Kuwahara.** `kuwahara4(uv, radius)` in the wash pass: mean and variance of four quadrants, output the mean of the least varied. `wash_radius` 1–4 internal px, default 2.
- [ ] **0112 [P1 S] Kuwahara on density.** Run the filter on the density values from 0103 so flattened regions keep saturated darks.
- [ ] **0113 [P2 M] Anisotropic option.** `wash_aniso` 0–1 rotates the four sectors to the local luma gradient from `sobel_luma`, so strokes follow leaf blades and fish flanks. Tier 0 only.
- [ ] **0114 [P2 S] Radius by region.** Scale the radius: water ×1.5, room ×1.5, plant ×1.0, fauna ×0.6. Water becomes one wash and fish keep their markings.
- [ ] **0115 [P2 S] Keep single-pixel eyes.** Where the fauna weight is high and a pixel is darker than all four neighbours by more than 0.25 luma, bypass the filter.
- [ ] **0116 [P2 S] Soft posterize.** After Kuwahara, quantize density into `wash_steps` (3–9, default 6) levels with a `smoothstep` shoulder of width `wash_softness`.
- [ ] **0117 [P2 S] Wandering thresholds.** Offset the posterize thresholds by `fbm4(uv * 3.0)` ±0.04 so glaze boundaries look brushed and do not read as contour lines.
- [ ] **0118 [P2 S] Temporal stability.** Blend the wash with the previous frame's wash by `wash_temporal` (0–0.6), using the feedback viewport from 0211, so flat areas do not shimmer when a fish passes.
- [ ] **0119 [P3 S] Radius by tier.** Multiply `wash_radius` by `internal_resolution.y / 288.0`.
- [ ] **0120 [P3 S] Cost switch.** Tier 1 caps the radius at 2. Tier 2 uses `bilateral5`.

### 2.3 Paper

- [x] **0121 [P1 M] Create `shaders/look_watercolor_finish.gdshader`.** Runs on `Display` at window resolution, samples the upscaled wash and applies paper. Register it as the watercolor `finish_shader`.
- [x] **0122 [P1 S] Cold-press grain.** `paper_height(FRAGCOORD.xy, paper_scale)` modulates value by ±`paper_strength` (default 0.06). The grain is fixed to the screen like a sheet.
- [ ] **0123 [P2 S] Paper kinds.** `paper_kind`: 0 hot-press, 1 cold-press, 2 rough, 3 rice paper with long fibres. Each sets `paper_scale`, octave gains and fibre density.
- [ ] **0124 [P2 S] Paper tints.** Warm white, cream, cool grey, tea-stained. Blackwater tanks default to tea-stained.
- [ ] **0125 [P2 S] Deckled border.** `deckle` 0–1 leaves an unpainted margin with a noisy edge; the image fades into bare paper over about 24 px.
- [ ] **0126 [P2 S] Paper tooth.** Shade 3% from `paper_normal` with light from the top left.
- [ ] **0127 [P2 S] Tape corners in photos.** In photo mode only, optional washi-tape corners drawn by the finish pass.
- [ ] **0128 [P3 S] Paper buckle.** A 1.5% value wave at about 0.3 cycles per screen, strongest where pigment is heavy.
- [ ] **0129 [P3 S] Sizing spots.** Rare resist spots where density drops to ×0.6. Seed from the tank slot id so each tank has its own sheet.
- [ ] **0130 [P3 S] Paper for other looks.** Parameterize the finish include so ink (rice paper) and pastel (toothy grey) reuse it.

### 2.4 Wet edges

- [x] **0131 [P1 M] Edge darkening.** Compute the gradient magnitude of smoothed density and add `wet_edge * g` to density within `wet_edge_width` px of a wash boundary. Every shape gets a rim of dried pigment.
- [ ] **0132 [P1 S] One-sided rims.** Darken only the denser side of the boundary, so light shapes get no halo.
- [ ] **0133 [P2 S] Rim saturation.** At rims, raise chroma 15% toward the wash's own hue.
- [ ] **0134 [P2 S] Rim strength by region.** Fauna 1.0, plant 0.8, hardscape 0.7, water 0.25, room 0.2.
- [ ] **0135 [P2 S] No rims on caustics.** Reuse the `caustic_false` test from the pixel outline (low saturation, small luma variance) to suppress rims on substrate light webs.
- [ ] **0136 [P2 S] Broken edges.** Multiply the rim by `0.6 + 0.4 * value_noise(uv * 90.0)`.
- [ ] **0137 [P2 S] Soft interior.** Where the gradient is low, add a 1-px blur so voxel face boundaries on one flank melt together.
- [ ] **0138 [P3 S] Wider rims on near subjects.** Reuse the pixel outline's two-band detector: where the near and far bands both fire, widen the rim to 2 px.
- [ ] **0139 [P3 S] Pooling.** Add `0.2 * max(-grad.y, 0.0)` to rims on the lower side of shapes.
- [ ] **0140 [P3 S] Edge debug.** `edge_debug` outputs the rim mask.

### 2.5 Granulation and pigment behaviour

- [x] **0141 [P1 S] Granulation.** In the finish pass, pigment settles in paper valleys: `col *= 1.0 - granulation * (1.0 - height) * (1.0 - luma)`. Default 0.18.
- [ ] **0142 [P2 S] Granulating and staining hues.** Scale granulation by hue: earths and deep blues ×1.4, greens ×0.8, reds and yellows ×0.4.
- [ ] **0143 [P2 S] Substrate granulates most.** ×1.6 where the classifier says substrate, so sand and soil read as gritty pigment.
- [ ] **0144 [P2 S] Dry brush.** Where `height > dry_brush_threshold` and density is low, leave the paper bare. Apply to stone and wood highlights.
- [ ] **0145 [P2 S] Flocculation in water.** Mottle the water wash ±5% with `fbm4` sampled at `uv + flow_screen.rg * look_time * 0.02`.
- [ ] **0146 [P2 S] Pigment separation.** Split the water colour into a warm and a cool part offset 1.5 px along the screen-space flow.
- [ ] **0147 [P3 S] Glaze count.** `glaze_layers` 1–3 re-applies the wash at lower strength with shifted thresholds.
- [ ] **0148 [P3 S] Lifted highlights.** Where tinted luma exceeds 0.92, subtract density in a soft 2-px blot.
- [ ] **0149 [P3 S] Spatter.** Sparse dark flecks seeded per tank in the lower third. Default 0; a photo-mode flourish.
- [ ] **0150 [P3 S] Pigment load slider.** `pigment_load` 0.6–1.4 as the player's "how strong is the paint" control.

### 2.6 Colour

- [ ] **0151 [P1 S] Limited pigment option.** `pigment_limit` on: project each wash colour onto the nearest blend of two pigments from a six-pigment set.
- [ ] **0152 [P1 S] Pigment sets per biotope.** `RenderLook.PIGMENT_SETS` keyed by the nine `biotope_palette_key` values, six pigments each. Planted: sap green, ultramarine, burnt sienna, raw umber, cadmium orange, quinacridone rose. Blackwater: sepia, indigo, gold ochre. Reef: cerulean, cobalt violet, coral.
- [ ] **0153 [P2 S] Pigments as a texture.** Build a 6×1 texture the way `_biotope_palette_textures` builds palettes. Uniform `pigment_set_tex`; switch with the biotope.
- [ ] **0154 [P2 S] Temperature split.** Shift dense areas 4° toward blue-violet and thin areas toward yellow. `temperature_split` 0–1.
- [ ] **0155 [P2 S] Greys from complements.** Where chroma is low, tint toward a mix of the frame's two dominant hues, computed on the CPU from a 32×18 downsample and passed as uniforms.
- [ ] **0156 [P2 S] Saturation ceiling.** Clamp chroma at `max_chroma` 0.78, except fauna, where `fauna_chroma_boost` allows 1.0.
- [ ] **0157 [P2 S] Keep species identity.** In the pigment-limit path, a neon stripe may not land on the same pigment pair as the water. Follow the rule in `AestheticsRuntime.protect_color_identity`.
- [ ] **0158 [P3 S] Night pigments.** Blend toward indigo and Payne's grey by `palette_night_blend`, keeping one warm pigment for lamps.
- [ ] **0159 [P3 S] Player pigment sets.** Read optional `user://pigments/*.hex` files of six colours and list them in the Look tab.
- [ ] **0160 [P3 S] Print gamut preview.** A toggle clamps to a narrower gamut so home-printed postcards match the screen.

### 2.7 Optional line

- [ ] **0161 [P2 S] Pencil underdrawing.** `ink_line` 0–1 draws a thin graphite line from `sobel_luma` of the unsmoothed frame, under the wash. Default 0.25.
- [ ] **0162 [P2 S] Line weight.** Vary line alpha with `value_noise` along the edge and thicken it on the shadow side.
- [ ] **0163 [P2 S] Line on life and hardscape only.** Suppress by the water and room weights.
- [ ] **0164 [P2 S] Line wobble.** Offset the line sample by ±0.75 px of low-frequency noise so it never traces a voxel edge exactly.
- [ ] **0165 [P2 S] Line colour.** `line_color`, default sepia `vec3(0.33, 0.24, 0.18)`.
- [ ] **0166 [P3 S] Construction marks.** Rare faint overshoot ticks at strong corners, photo mode only.
- [ ] **0167 [P3 S] Eyes stay ink.** Fish pupils take the line colour regardless of wash.
- [ ] **0168 [P3 S] Leaf midribs.** One faint line along each leaf's long axis from the gradient field of 0113.
- [ ] **0169 [P3 S] Fade line under motion.** Reduce `ink_line` by local frame-to-frame luma change so fast fish do not drag crawling lines.
- [ ] **0170 [P3 S] Line debug.** `line_debug` outputs the line mask.

### 2.8 Light on paper

- [x] **0171 [P1 S] Reserve the whites.** Pixels above `reserve_white` (0.86) go to bare paper with a soft edge. Caustic webs, bubble highlights and the meniscus become unpainted paper.
- [ ] **0172 [P2 S] God rays as lifted bands.** In the water region, where the frame is brighter than its 13-tap blur by more than 0.06, subtract density.
- [ ] **0173 [P2 S] Glow as a wet halo.** Replace `selective_glow` with a ring of reduced density and a warm tint around emissive sources, sized by `bloom_strength`.
- [ ] **0174 [P2 S] Shadows are glazes.** Under hardscape and floaters add a cool transparent glaze (density plus hue shift).
- [ ] **0175 [P2 S] No black.** Cap density so the darkest value is `paper_tint * 0.12`, tinted indigo or sepia by biotope.
- [ ] **0176 [P2 S] Value plan.** Every 0.5 s measure median luma from a 32×18 downsample and nudge `pigment_load` to keep it at 0.55–0.65 of paper white.
- [ ] **0177 [P3 S] Lamp at night.** The fixture becomes a pale warm disc with a granulated edge.
- [ ] **0178 [P3 S] Do not double the fish rim.** `fauna_rim` already darkens fish edges in 3D. Check it against `wet_edge` and lower the fauna rim scale if both stack.
- [ ] **0179 [P3 S] Backlit silhouettes.** Under lighting preset `backlit_jungle`, subjects are one flat dark glaze with a paper halo.
- [ ] **0180 [P3 S] Tank light on the room.** The room side of the frame gets a warm gradient glaze from the tank's screen position.

### 2.9 Time of day

- [ ] **0181 [P2 S] Dawn.** Thin washes (`pigment_load` ×0.85), warm paper, a rose glaze from the top.
- [ ] **0182 [P2 S] Noon.** Full chroma and the strongest reserved whites.
- [ ] **0183 [P2 S] Dusk.** A graded wash from gold to violet over the whole sheet, strength from `sunset_warmth`.
- [ ] **0184 [P2 S] Night.** A nocturne branch driven by `palette_night_blend`: indigo wash, lights as lifted discs, fish as dark shapes with one lit edge.
- [ ] **0185 [P2 S] Moonlight.** A cool lifted streak on the surface and a pale rim on upper fish surfaces, from the `moonlight` level.
- [ ] **0186 [P3 S] Storm.** Under lighting preset `storm`, heavier granulation and a diagonal dry-brush streak in the window area.
- [ ] **0187 [P3 S] Smooth day.** All time-of-day params lerp from `day_phase`. Capture a 24-frame day strip and check for steps.
- [ ] **0188 [P3 S] Lamp-off settle.** When the fixture turns off, density eases up 8% and back over 2 s.
- [ ] **0189 [P3 S] Seasonal paper.** Cooler paper in winter, warmer in summer, from `AquariumVisuals.seasonal_palette_shift`.
- [ ] **0190 [P3 S] Away recap in the look.** The recap card thumbnail is taken after the look's passes.

### 2.10 Tuning and presets

- [ ] **0191 [P1 S] Three watercolor presets.** `Loose` (radius 3, strong bleed, rough paper), `Botanical` (radius 1.5, line 0.5, hot-press), `Nocturne` (night branch bias). Param bundles in the registry.
- [ ] **0192 [P2 S] Biotope defaults.** Each `biotope_palette_key` picks a preset and paper tint on first use.
- [ ] **0193 [P2 S] Scenario review.** Capture all `TANK_PRESETS` under `Loose`. Fix the three worst frames by changing region scales.
- [ ] **0194 [P2 S] Vessel review.** Check `fishbowl`, `round_column` and `hex_pan`. The glass rim should read as one confident line.
- [ ] **0195 [P2 S] Small-fish legibility.** A school of 12-px `ember_tetra` stays countable. If not, lower the fauna radius scale.
- [ ] **0196 [P2 S] Top-down review.** Check the `top` preset and pond mode. Floaters read as flat washes with strong rims.
- [ ] **0197 [P3 S] Macro review.** At `MACRO_MIN_RADIUS`, voxel faces read as brush dabs. Scale `wash_radius` with a camera-radius uniform.
- [ ] **0198 [P3 S] Sign-off sheet.** Nine biotopes × four times of day under `output/`, referenced in the commit.
- [ ] **0199 [P3 S] Coachmark.** After 20 minutes of play, one hint: "Try the Watercolor look", opening the Look tab.
- [ ] **0200 [P3 S] Record cost.** Run `dev/look_cost_probe.gd` and record watercolor full and lite in `docs/MOTION_BUDGET.md`.
