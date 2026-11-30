# BEAUTY 2000 · Volume 02 — fluid pigment water and material response (0201–0400)

Rules, format and guards: [README.md](README.md).

## 03 · Fluid water: pigment carried by the real current (0201–0300)

The water in the watercolor look is a low-resolution pigment buffer in screen space. Each frame it is pushed along a screen-space projection of `iaq_flow_tex`, diffused a little, and fed by whatever is in the tank. The wash pass then paints the water region from it.

**Verify:** `dev/look_clip.gd` (item 0066) on `valli_jungle` with the filter running; watch the GIF. Pigment must drift the way `flow_particles` motes drift.

### 3.1 FlowScreen: the current as a 2D map

- [x] **0201 [P1 M] Spike: sample `iaq_flow_tex` from a canvas shader.** Create `shaders/flow_screen.gdshader` (`canvas_item`) that includes `flow_field.gdshaderinc` and outputs `iaq_flow_at(vec3(0.0))` as colour. Put it on a `ColorRect` in a 128×72 SubViewport named `FlowScreen` under `main.tscn`'s root. If it compiles and shows non-zero colour on macOS Metal with the mobile renderer, continue; if not, do 0204 and skip 0202–0203.
- [x] **0202 [P1 M] Reconstruct the view ray.** Push `flow_inv_view_proj` (`Projection`) and `flow_cam_pos` from `main.gd` each frame from the active `Camera3D`. In the shader, build the world ray for each `UV`, slab-test it against the box `iaq_flow_box.xyz` .. `+ iaq_flow_dims.xyz * iaq_flow_box.w`, and write coverage to A.
- [x] **0203 [P1 M] March and project.** Take 6 samples between ray entry and exit, average `iaq_flow_at`, then project the averaged velocity to screen by transforming `p` and `p + v * 0.1` with `flow_view_proj` and differencing. Output RG = screen velocity encoded as `0.5 + v * flow_encode_scale`, B = mean `iaq_flow_turb`.
- [x] **0204 [P1 M] CPU fallback.** If 0201 fails on a platform, `scripts/flow_screen_cpu.gd` fills a 32×18 `Image` every 4 frames by calling `TankFlowField.sample()` at 4 depths along `Camera3D.project_ray_normal` per texel, and uploads it as `flow_screen_tex` with linear filtering. Same channel layout.
- [ ] **0205 [P1 S] Publish `flow_screen_tex`.** `main.gd` passes the FlowScreen viewport texture (or the CPU texture) to the look pass material and to `PigmentField`. Build the viewport only when the active look has `uses_pigment_field`.
- [ ] **0206 [P2 S] Weight samples toward the front.** Weight the 6 march samples by `exp(-t * 1.5)` so the current near the front glass dominates what the viewer reads.
- [ ] **0207 [P2 S] Orthographic camera.** Handle `Camera3D.PROJECTION_ORTHOGONAL` (pond and top-down presets) in the ray build: parallel rays from a per-pixel origin.
- [ ] **0208 [P2 S] Non-box vessels.** For `tank_shape_id` cylinder, sphere and hex, multiply coverage by the classifier's water weight in the look pass so pigment never shows outside the glass.
- [ ] **0209 [P2 S] Debug view.** `flow_debug` in the look pass draws `flow_screen_tex` as hue (direction) and value (speed). Capture it once and keep the PNG under `output/` for reference.
- [x] **0210 [P2 S] Smoke.** `smoke_flow_screen.gd`: with a filter jet configured, the CPU fallback's centre texel has non-zero velocity and coverage 1; with no field (`iaq_flow_dims.w == 0`) the map is neutral.

### 3.2 Pigment buffers

- [x] **0211 [P1 M] Create `scripts/pigment_field.gd`.** `class_name PigmentField extends Node`. Owns two SubViewports `PigmentA` and `PigmentB` (256×144, `transparent_bg`, no 3D, `UPDATE_ONCE` alternating each frame), each holding a `ColorRect` with `pigment_step.gdshader` that reads the other viewport's texture. Exposes `texture()`.
- [x] **0212 [P1 S] Buffer format.** RGB = pigment density per subtractive channel (0 = clear water), A = wetness. Request `use_hdr_2d` on the two viewports so density does not band; if unavailable, store density × 0.25.
- [x] **0213 [P1 S] Wire it into `main.gd`.** Create `PigmentField` in `_ensure_post_pipeline` when the look asks for it, free it when it does not, and pass `pigment_tex` to the look pass material.
- [x] **0214 [P1 S] Follow pause and quit.** `PigmentField` stops stepping when `_sync_viewport_update_mode` disables rendering and clears on tank switch.
- [x] **0215 [P2 S] Resolution by tier.** 256×144 on tier 0, 192×108 on tier 1, off on tier 2 (`look_watercolor_lite`).
- [x] **0216 [P2 S] Step rate.** Step at 30 Hz regardless of frame rate using an accumulator; pass `dt` to the shader so behaviour is frame-rate independent.
- [x] **0217 [P2 S] Clear and prewarm.** `PigmentField.clear()` zeroes both buffers; `prewarm(seconds)` runs N steps on tank load so the first frame already has drift.
- [x] **0218 [P2 S] Save nothing.** Pigment is cosmetic. Do not add it to save data; note this in the script header.
- [x] **0219 [P2 S] Debug view.** `pigment_debug` in the look pass shows the buffer directly, with wetness in the alpha of a checkerboard.
- [x] **0220 [P2 S] Smoke.** `smoke_pigment_field.gd`: building and freeing the field leaks no nodes, and `texture()` is non-null after one step. (Headless has no image; assert structure only.)

### 3.3 Advection and diffusion

- [x] **0221 [P1 M] Create `shaders/pigment_step.gdshader`.** Semi-Lagrangian advection: `prev = texture(pigment_prev, UV - vel * dt * advect_gain)` where `vel` decodes `flow_screen_tex.rg`. Output the advected value.
- [x] **0222 [P1 S] Diffuse.** Blend the advected value with a 5-tap cross blur by `diffusion * dt`. Default gives a spot that doubles its radius in about 4 s.
- [x] **0223 [P1 S] Fade.** Multiply density by `exp(-dt / pigment_life)` (default 14 s) and wetness by `exp(-dt / wet_life)` (default 5 s), so the water always clears.
- [x] **0224 [P2 S] Turbulent stirring.** Offset the advection lookup by a curl-noise vector scaled by `flow_screen_tex.b`, so pigment near the filter outflow feathers and pigment in still corners holds its shape.
- [x] **0225 [P2 S] Buoyant drift.** Add a small constant downward screen velocity (`settle`) so heavy pigments sink slowly. Per-stamp sign lets warm plumes rise.
- [x] **0226 [P2 S] Confine to water.** Multiply by `flow_screen_tex.a` each step so pigment never leaves the tank silhouette.
- [x] **0227 [P2 S] Stop at solids.** In the look pass, write a low-res "solid" mask (substrate + hardscape weights from the classifier) to a uniform texture every 8 frames; the step shader damps velocity into solid texels so pigment pools against rocks.
- [x] **0228 [P2 S] MacCormack option.** Tier 0 only: one forward and one backward lookup with a clamp, to keep thin filaments from blurring away.
- [x] **0229 [P3 S] Vorticity sharpening.** Add a small unsharp term proportional to local turbulence so eddies show as curls.
- [x] **0230 [P3 S] Frame-rate test.** Run `dev/look_clip.gd` at 30 and 60 fps; a stamp must travel the same distance in 3 s in both.

### 3.4 Staying stable under the camera

- [x] **0231 [P1 M] Reproject on camera move.** Each step, map `UV` through `prev_view_proj * inverse(view_proj)` for a point on the plane through the tank centre facing the camera, and sample the previous buffer there. Pan and dolly then carry the pigment with the tank.
- [x] **0232 [P1 S] Fade on orbit.** Screen-space pigment cannot survive a large orbit. Multiply density by `1.0 - clamp(orbit_rate * orbit_fade, 0.0, 0.5)` per step, with `orbit_rate` from the change in camera yaw and pitch.
- [x] **0233 [P2 S] Reset on cuts.** Call `PigmentField.clear()` then `prewarm(1.0)` on `apply_camera_preset`, follow-target change and photo-mode angle jumps.
- [x] **0234 [P2 S] Auto-orbit.** With `set_auto_orbit_speed` active, lower `pigment_life` to 6 s so slow rotation does not smear old pigment across the frame.
- [x] **0235 [P2 S] Zoom.** Scale stamp radius by projected size (`camera.unproject_position` of two points one voxel apart), so a wake is the same width in tank terms at any zoom.
- [x] **0236 [P2 S] Window resize.** Rebuild both buffers on `_apply_display_layout` when the aspect ratio changes.
- [x] **0237 [P2 S] Handheld camera.** Feed `CameraController.handheld_offset` into the reprojection so photo-mode sway does not shear the pigment.
- [x] **0238 [P3 S] Split views.** Disable the pigment field in any multi-view layout and fall back to the static water wash.
- [x] **0239 [P3 S] Depth bias.** Reproject using a plane at one third of the tank depth from the front glass instead of the centre and compare; keep the one with less visible slip.
- [x] **0240 [P3 S] Slip probe.** `dev/look_clip.gd` with a scripted 30° orbit; measure the centroid drift of one stamp against its projected world position and print it.

### 3.5 Painting the water from the buffer

- [x] **0241 [P1 M] Composite pigment into the water wash.** In `look_watercolor.gdshader`, where the water weight is above 0.3, add `pigment_tex.rgb * pigment_gain` to the density from 0103 before the Kuwahara step.
- [x] **0242 [P1 S] Base water wash.** The water's own colour comes from the frame (it already carries `shallow_color`/`deep_color`, tannin and bloom). Reduce its density by `water_wash_thin` (default 0.35) so the base reads as a pale wash and the pigment field supplies the life.
- [x] **0243 [P2 S] Pigment passes behind subjects.** Multiply the composite by `1.0 - fauna_weight` and `1.0 - plant_weight` so fish and leaves stay crisp over the drifting colour.
- [x] **0244 [P2 S] Wetness softens edges.** Where `pigment_tex.a` is high, widen the wet-edge blur of 0137 by up to 2 px so shapes near fresh pigment bleed into the water.
- [ ] **0245 [P2 S] Granulate along streamlines.** Sample the paper granulation at `uv + flow * 0.01` in the water region so the grain appears to lie along the current.
- [ ] **0246 [P2 S] Depth tint.** Multiply pigment density by a vertical ramp so pigment near the substrate reads slightly darker and cooler, matching `depth_absorption`.
- [ ] **0247 [P2 S] Tannin base.** Under blackwater (`tannin_depth_ramp > 0`), seed the whole buffer with a low sepia density that never fully fades.
- [ ] **0248 [P2 S] Bacterial bloom base.** When `bacterial_bloom > 0`, seed a milky pale-green density and raise diffusion, so a bloom looks like dirty brush water.
- [ ] **0249 [P3 S] Night.** At night multiply pigment gain by 0.6 and shift it toward indigo; only emissive stamps (0258) stay bright.
- [ ] **0250 [P3 S] Pixel look option.** Offer the pigment composite to the pixel look as `pixel_pigment` (default 0): quantized after compositing, it reads as dithered colour drift. Item is complete when it is off by default and verified at 0.3.

### 3.6 What bleeds: creatures

- [x] **0251 [P1 M] Stamp API.** `PigmentField.stamp(world_pos: Vector3, radius: float, color: Color, strength: float, rise: float = 0.0)` projects to buffer UV with `Camera3D.unproject_position`, drops stamps outside the frame or behind the camera, and queues up to 32 per step in uniform arrays `stamp_a[32]` (uv, radius, strength) and `stamp_b[32]` (rgb density, rise).
- [x] **0252 [P1 S] Fish leave a trace of their colour.** In `fish.gd`, at most twice a second per fish and only when speed exceeds 30% of max, call `stamp` at the tail with the fish's `base_color` at strength 0.05. Route through `World` so `fish.gd` does not reach into `main`.
- [x] **0253 [P1 S] Budget the stamps.** `PigmentField` keeps the 32 strongest stamps per step, preferring those nearest the screen centre. A school of 80 fish must not exceed the budget.
- [ ] **0254 [P2 S] Darts bleed more.** On burst or startle, stamp three times along the path at strength 0.15.
- [ ] **0255 [P2 S] Accent colour from fins.** Bettas, guppies and other long-finned fish (`fin_length_factor > 1.3`) stamp `tail_color` instead of `base_color`.
- [ ] **0256 [P2 S] Displays bloom.** During courtship or flare, stamp a wide soft bloom (radius ×3, strength 0.2) of `accent_color` around the body once per second.
- [ ] **0257 [P2 S] Schools draw a ribbon.** For shoaling species, one stamp per school at the school centroid with the average colour, in addition to a reduced per-fish rate.
- [ ] **0258 [P2 S] Glow stamps.** Fish with `bioluminescence > 0` stamp *negative* density (lifted paper) at night, so they leave a pale trail.
- [ ] **0259 [P3 S] Shrimp and snails.** Shrimp tail-flips stamp a tiny puff of their body colour; snails stamp nothing.
- [ ] **0260 [P3 S] Sickness.** A fish below 40% health stamps a thin grey-green instead of its colour.

### 3.7 What bleeds: events

- [x] **0261 [P1 S] Food clouds.** `_play_feed_vfx` and `world.spawn_feeding_boil` stamp a warm ochre bloom at the drop point with `rise = -1` (sinking).
- [x] **0262 [P1 S] Glass taps.** `world.spawn_glass_tap_ripples` stamps a ring: eight small negative-density stamps on a circle, so a tap lifts a pale ring out of the wash.
- [ ] **0263 [P2 S] Substrate dust.** `spawn_substrate_dust` and `spawn_creature_substrate_dust` stamp a low, wide earth-coloured puff taking its colour from the cell's `TerrainVoxelGrid.DISPLAY_RAMP`.
- [ ] **0264 [P2 S] Bubble columns.** `_emit_rising_bubbles` stamps negative density with `rise = 1` once per second at the airstone, so the column reads as a streak of bare paper.
- [ ] **0265 [P2 S] Filter outflow.** `_emit_filter_outflow` stamps a faint cool tint at the jet so the eye can find where the current begins.
- [ ] **0266 [P2 S] Waste.** `waste_particle.gd` particles stamp a small dark dab when they land.
- [ ] **0267 [P2 S] Pearling.** Plants with active pearling emitters stamp a faint yellow-green at the canopy at noon.
- [ ] **0268 [P2 S] Water change.** During a water change, sweep a band of zero-density "clean water" down from the surface: scale the whole buffer by a vertical wipe.
- [ ] **0269 [P3 S] Deaths and births.** A death stamps a slow dark bloom that sinks; a birth stamps a small bright rose bloom that rises.
- [ ] **0270 [P3 S] Predation.** `AquariumVisuals.spawn_predation_flash` stamps a sharp crimson dab with high diffusion.

### 3.8 Wet-in-wet behaviour

- [ ] **0271 [P2 M] Backruns.** Where a wet stamp (high A) meets drying pigment (low A, high RGB), push pigment outward from the wet side: advect density along the wetness gradient by `backrun_gain`. Produces the cauliflower edge.
- [ ] **0272 [P2 S] Edge deposit.** As wetness falls through 0.2, add `edge_deposit * |grad(density)|` to density once, so a drying bloom keeps a dark outline for the rest of its life.
- [ ] **0273 [P2 S] Colour mixing.** Mix overlapping pigments subtractively (add densities). Check that blue wake over yellow food cloud gives green.
- [ ] **0274 [P2 S] Charging.** A stamp into high wetness spreads at 2× diffusion for its first second.
- [ ] **0275 [P2 S] Salt texture.** Rare: where turbulence is near zero and wetness is mid, punch small star-shaped holes in density, seeded per tank. `salt` default 0.
- [ ] **0276 [P3 S] Lifting.** A fast fish passing through dense pigment removes some of it along its path (negative stamp scaled by local density).
- [ ] **0277 [P3 S] Drips.** With `drips` on (photo mode), pigment that reaches the bottom edge of the water runs 6–20 px into the deckle margin.
- [ ] **0278 [P3 S] Two-pigment separation.** Advect the R channel 5% faster than B so plumes fringe warm on their leading edge.
- [ ] **0279 [P3 S] Bloom on calm.** When mean turbulence is under a threshold for 20 s, slowly grow one large soft bloom at the calmest texel.
- [ ] **0280 [P3 S] Presets.** `Still pond`, `Stream`, `Storm in a teacup` bundles of `advect_gain`, `diffusion`, `pigment_life`, `backrun_gain` in the registry params.

### 3.9 Surface and light in the fluid

- [ ] **0281 [P2 S] Surface line.** Paint the waterline as one confident stroke: a 2-px density line at `water_surface_y` projected to screen, wobbling with the surface lift in `water.gdshader`'s vertex stage.
- [ ] **0282 [P2 S] Surface ripples lift pigment.** `spawn_burst_ripple` and `spawn_surface_dimple` stamp short negative arcs just under the surface line.
- [ ] **0283 [P2 S] Caustics stir light.** In the water region, modulate reserved whites (0171) by a pattern advected with the flow so light patches drift with the current.
- [ ] **0284 [P2 S] God rays cut the wash.** Light shafts subtract pigment density along their screen footprint, widening toward the bottom.
- [ ] **0285 [P2 S] Surface film.** When `surface_film > 0`, add an iridescent thin glaze under the surface line.
- [ ] **0286 [P3 S] Floaters cast pigment shade.** Under floating plants, add a cool glaze that drifts with the surface flow.
- [ ] **0287 [P3 S] Heater shimmer.** At `heater_world_pos`, stamp a rising clear plume (`rise = 1`, negative density, low strength).
- [ ] **0288 [P3 S] Meniscus pooling.** Darken the wash within 3 px of the glass edges, as pigment pools at a taped border.
- [ ] **0289 [P3 S] Rain.** When `window_weather` is rain and the tank is open-topped, stamp small rings along the surface line.
- [ ] **0290 [P3 S] Moon path.** At night with moonlight on, a vertical lifted streak under the moon's screen position, broken by the flow.

### 3.10 Cost, fallbacks, sign-off

- [ ] **0291 [P1 S] Measure it.** Add FlowScreen and PigmentField to `dev/look_cost_probe.gd`. Record ms at tier 0 and tier 1.
- [ ] **0292 [P1 S] Static fallback.** With the pigment field off, the water wash uses `fbm4(uv + flow_dir * look_time)` with a single averaged flow direction pushed from `TankFlowField.sample()` at the tank centre.
- [ ] **0293 [P2 S] Adaptive.** `_apply_adaptive_shader_cost` halves the pigment step rate before it drops the field.
- [ ] **0294 [P2 S] Stamp cap smoke.** A smoke stamps 200 times in one step and asserts the queue holds 32.
- [ ] **0295 [P2 S] Reduced motion.** Under reduced motion, `advect_gain` × 0.25 and no turbulence stirring.
- [ ] **0296 [P2 S] Photo mode quality.** `begin_screenshot_boost` raises the pigment buffer to 512×288 for the shot and restores it after.
- [ ] **0297 [P2 S] Review on six tanks.** Capture clips of `valli_jungle`, `blackwater_biotope`, `reef`, `betta_tank`, `tetra_school`, `fishbowl`. Fix the worst artifact in each.
- [ ] **0298 [P3 S] Player control.** One slider, "Bleed", maps to `pigment_gain` and stamp strength together.
- [ ] **0299 [P3 S] Teaching toast.** The first time the player feeds under watercolor, a toast: "Colour follows the current."
- [ ] **0300 [P3 S] Record in the architecture doc.** Add FlowScreen and PigmentField, their sizes and update rates, to the Looks subsection from 0084.

## 04 · How each material paints (0301–0400)

Spatial shaders can help the look by simplifying themselves when a painterly look is active. One global, `iaq_look_flat`, tells them how far to go.

**Verify:** captures of `valli_jungle` and `mbuna_rift` under watercolor; then one pixel capture to confirm nothing changed when `iaq_look_flat` is 0.

### 4.1 Look-aware globals

- [x] **0301 [P1 S] Add `iaq_look_flat`.** A float in `project.godot [shader_globals]` (no comment), default 0. `main.gd` sets it from `RenderLook.LOOKS[id].flatten` on look change with `RenderingServer.global_shader_parameter_set`.
- [x] **0302 [P1 S] Add `iaq_look_id`.** An int global for the rare case a material needs a branch per look. Keep the list of ids in `RenderLook.SHADER_IDS`.
- [x] **0303 [P1 S] Declare both once.** `shaders/look_globals.gdshaderinc` declares the two globals; spatial shaders include it. Follow the "declared in one place" rule that `flow_field.gdshaderinc` uses.
- [x] **0304 [P1 S] Smoke.** `smoke_look_globals.gd`: both globals exist in project settings, and `iaq_look_flat` is 0 under `pixel`. Extend `smoke_autoload_contract.gd`-style parsing to assert `[shader_globals]` has no comment lines.
- [x] **0305 [P2 S] Grain off under paint.** `substrate_grain.gdshaderinc` and `grain_variation` in `voxel.gdshader` scale by `1.0 - iaq_look_flat`. Paper supplies the grain.
- [ ] **0306 [P2 S] Fewer light steps.** Where shaders posterize light (`beam_posterize`, face-lighting constants), widen the steps under `iaq_look_flat` so each surface is two or three flat tones.
- [ ] **0307 [P2 S] Caustic contrast.** `caustic_intensity` in `caustics.gdshader`, `substrate_caustic.gdshader` and the fauna path is multiplied by `mix(1.0, 1.4, iaq_look_flat)` so reserved whites (0171) have something to catch.
- [ ] **0308 [P2 S] Room haze.** `room_haze_strength` rises by 30% under `iaq_look_flat` so the room falls back into a pale wash.
- [ ] **0309 [P2 S] Motes.** `mote.gdshader` `glint` is multiplied by `1.0 - 0.5 * iaq_look_flat`; fewer sparkles, since each becomes a paper fleck.
- [ ] **0310 [P3 S] Document the contract.** Add a table of which shader reads `iaq_look_flat` and what it changes to `docs/ARCHITECTURE.md`.

### 4.2 Fish bodies

- [x] **0311 [P1 S] Flatten face lighting.** In `fauna_mm_common.gdshaderinc`, lerp the FLANK 1.22 / TOP 1.00 / BELLY 0.60 face terms toward 1.10 / 1.00 / 0.78 by `iaq_look_flat`. The fish becomes two washes: body and belly shadow.
- [ ] **0312 [P1 S] Keep the belly shadow hue.** Under paint, tint the belly term toward the complement of the body hue by 10% so the shadow is coloured, not grey.
- [ ] **0313 [P2 S] Metallic catch as reserved paper.** `metallic_strength` highlights push output above the `reserve_white` threshold under `iaq_look_flat`, so scales glint as bare paper.
- [ ] **0314 [P2 S] Iridescence as a second pigment.** `irid_strength` bands shift hue by a fixed ±25° step under paint, so they read as a deliberate second colour dropped into the wash.
- [ ] **0315 [P2 S] SSS as warm bleed.** `sss_strength` adds warm colour at thin parts; under paint raise it 20% so backlit fins glow.
- [ ] **0316 [P2 S] Pattern edges.** In the wash pass, where the fauna weight is high, reduce the Kuwahara radius further across strong hue changes so stripes and bars keep hard edges.
- [ ] **0317 [P2 S] Belly flash.** `belly_flash` pushes to reserved white for its duration under paint.
- [ ] **0318 [P2 S] Tiny fish.** For bodies under 10 px on screen, raise `fauna_chroma_boost` so a school reads as dabs of pure pigment.
- [ ] **0319 [P3 S] Large fish.** For bodies over 120 px on screen (oscar, discus in macro), allow one extra wash step so the flank has form.
- [ ] **0320 [P3 S] Portrait check.** Run `dev/fish_portrait.tscn` under watercolor for betta, discus, neon_tetra, corydoras, pufferfish and look at each.

### 4.3 Fins and translucency

- [ ] **0321 [P1 S] Fins as thin wash.** `fin_translucency` already thins fins. Under paint, output fin pixels at 60% density so the water shows through.
- [ ] **0322 [P2 S] Fin edge.** Fin tips get the wet-edge rim at full strength: mark them by writing slightly higher saturation at fin-edge voxels in `_add_tail_fin_voxel` and `_add_dorsal_fin_voxel` colours.
- [ ] **0323 [P2 S] Fin rays.** For `tail_shape` fan and lyre, alternate fin voxel value by ±4% along the ray direction so the wash shows rays.
- [ ] **0324 [P2 S] Veil tails bleed.** Fins with `fin_length_factor > 1.5` stamp pigment continuously at low strength (0255) so the trailing edge dissolves into the water.
- [ ] **0325 [P2 S] `voxel_translucent.gdshader`.** Add `iaq_look_flat` handling: translucent voxels output a paler, slightly cooler colour so jellies and egg cases read as glazes.
- [ ] **0326 [P3 S] Pectoral blur.** Fast pectoral fins render at 40% density under paint, suggesting motion.
- [ ] **0327 [P3 S] Glass cat and ghost fish.** `glass_cat` body pixels use the translucent path so only spine and eye are painted.
- [ ] **0328 [P3 S] Shrimp shells.** `shrimp.gd` translucent morphs take the 60% density path.
- [ ] **0329 [P3 S] Snail shells stay opaque.** Confirm `snail_shell.gd` colours do not hit the translucent path; shells should be the densest small shapes in frame.
- [ ] **0330 [P3 S] Eggs.** `egg.gd` visuals output a pale ring with a darker centre under paint.

### 4.4 Plants

- [x] **0331 [P1 S] Two-tone leaves.** In `foliage.gdshader`, reduce per-voxel value variation by `iaq_look_flat` and keep only the light/shadow side split from `foliage_light_dir`.
- [ ] **0332 [P1 S] SSS as yellow glaze.** `sss_strength` output is shifted toward a warm yellow-green under paint so backlit leaves are a different pigment from shaded ones.
- [ ] **0333 [P2 S] Leaf edge rim.** In the wash pass the plant weight gets rim scale 0.8 (0134); confirm on `anubias_barteri` and `vallisneria_spiralis` and adjust.
- [ ] **0334 [P2 S] Canopy masses.** Raise the plant Kuwahara radius with distance from camera so a far stem bush is one mass and a near leaf is a shape.
- [ ] **0335 [P2 S] Variegation survives.** For leaves with the `variegation` modifier, raise local contrast before the wash so the pale margin is not averaged away.
- [ ] **0336 [P2 S] Senescent leaves.** `foliage_senescent_mm.gdshader` output shifts to raw sienna and gets extra granulation in the finish pass via a small saturation cue.
- [ ] **0337 [P2 S] Red stems.** `rotala_macrandra`, `ludwigia_super_red` and `alternanthera_reineckii` keep chroma above the 0156 ceiling: treat high-saturation plant pixels as fauna for the chroma clamp.
- [ ] **0338 [P3 S] Carpets as stipple.** Carpet species (`monte_carlo`, `hc_cuba`, `dwarf_hairgrass`, `glossostigma`) render as a flat wash with dry-brush flecks from 0144.
- [ ] **0339 [P3 S] Moss as blot.** `java_moss`, `christmas_moss`, `weeping_moss` take a larger wash radius and a soft edge with no rim.
- [ ] **0340 [P3 S] Plant inspect check.** Run `dev/plant_inspect.tscn` under watercolor on five species and look.

### 4.5 Substrate

- [ ] **0341 [P1 S] One wash per bed.** `substrate_opaque.gdshader` and `substrate_caustic.gdshader` drop `grain_variation` and `grain_population` contrast under `iaq_look_flat`; the bed is a graded wash from `cap_color` to `soil_color`.
- [ ] **0342 [P2 S] Granulation carries the grain.** Confirm 0143 gives sand and gravel their texture. Tune the multiplier per `CellMaterial` using a material cue in colour (sand lighter, soil darker).
- [ ] **0343 [P2 S] Layer line.** The `boundary_wave` line between cap and soil is drawn as one dark stroke under paint.
- [ ] **0344 [P2 S] Contact shadows as glaze.** `contact_ao_points` and `blob_shadow_points` output a cooler, more saturated shadow under paint (not just darker).
- [ ] **0345 [P2 S] Caustic webs on the bed.** With 0307, check that reserved whites on the substrate form connected webs, not specks. Lower `caustic_scale` under paint if needed.
- [ ] **0346 [P2 S] Wet line.** `wet_line_y` at the glass becomes a dark pooled line.
- [ ] **0347 [P3 S] Mulm.** Mulm voxels (`add_mulm_voxel`) render as loose dark dabs with no rim.
- [ ] **0348 [P3 S] White sand.** `WHITE_SAND` and `CRUSHED_CORAL` are mostly bare paper with a pale shadow wash.
- [ ] **0349 [P3 S] Dark soil.** `DARK_SOIL` and `AQUASOIL` cap density at the 0175 limit so the bed never turns black.
- [ ] **0350 [P3 S] Slope shading.** `slope_hint` drives a graded wash darker in hollows.

### 4.6 Hardscape

- [ ] **0351 [P1 S] Stone in three tones.** `make_hardscape` materials posterize to light, mid and shadow under `iaq_look_flat`, with the mid tone carrying the stone's hue.
- [ ] **0352 [P2 S] Dry-brush highlights.** Stone light faces sit just under the `dry_brush_threshold` cue so paper tooth breaks them up.
- [ ] **0353 [P2 S] Driftwood grain as strokes.** Along each `driftwood_form.gd` Bezier, alternate voxel value by ±5% in bands following the curve so the wash shows long strokes.
- [ ] **0354 [P2 S] Wood in warm darks.** Driftwood shadow tone shifts toward burnt umber, never neutral grey.
- [ ] **0355 [P2 S] Biofilm.** `_apply_biofilm_tints` output reads as a green-grey glaze over stone and wood; cap its saturation.
- [ ] **0356 [P2 S] Moss on wood.** Moss attached to hardscape keeps a soft edge against the wood and a rim against the water.
- [ ] **0357 [P3 S] Lava rock.** `LAVA_ROCK` gets the strongest granulation of any surface.
- [ ] **0358 [P3 S] Seiryu-style stone.** Pale veins survive: raise local contrast on high-luma thin features before the wash.
- [ ] **0359 [P3 S] Ornaments.** `aquascape_object_meshes.gd` ornaments (torii, castle, amphora, shipwreck) take the line of 0161 at 1.5× so they read as drawn objects.
- [ ] **0360 [P3 S] Crystal spire.** `crystal_spire` emissive faces go to reserved white with a coloured halo (0173).

### 4.7 Glass and vessel

- [x] **0361 [P1 S] Glass as line.** Under `iaq_look_flat`, `glass.gdshader` lowers `face_veil` to near zero and raises `rim_brightness`, so the tank is drawn by its edges.
- [ ] **0362 [P2 S] Rim as reserved white.** The top rim highlight exceeds `reserve_white`.
- [ ] **0363 [P2 S] Reflections off.** `reflection_strength`, `room_reflection_flip` and `corner_ghost` scale by `1.0 - iaq_look_flat`; reflections confuse a wash.
- [ ] **0364 [P2 S] Silicone seams.** `_add_glass_silicone_seams` render as thin graphite lines.
- [ ] **0365 [P2 S] Algae on glass.** `green_dust` and `biofilm` on the panes read as a dry-brushed green glaze.
- [ ] **0366 [P2 S] Condensation.** `condensation` becomes small lifted dots.
- [ ] **0367 [P3 S] Fishbowl.** `_build_sphere_glass` under paint: one ellipse line plus one curved highlight.
- [ ] **0368 [P3 S] Stand and trim.** `_add_black_base_trim` and `_build_tank_stand` are a single dark neutral wash with a dry-brush top edge.
- [ ] **0369 [P3 S] Lid and fixture.** The light fixture housing is a flat grey shape with a warm halo.
- [ ] **0370 [P3 S] Waterline on glass.** `scum_line` and `waterline_refract` merge into the surface line of 0281.

### 4.8 Bubbles, particles, ripples

- [ ] **0371 [P1 S] Bubbles as rings.** `bubble.gdshader` under `iaq_look_flat`: transparent centre, one dark arc, one reserved-white dot.
- [ ] **0372 [P2 S] Marine snow.** Halve the `MarineSnow` emitter amount under paint and let each remaining mote exceed `reserve_white`.
- [ ] **0373 [P2 S] Flow particles.** `flow_particles.gdshader` motes become short strokes: stretch each along its velocity by 3× under paint.
- [ ] **0374 [P2 S] Surface ripples.** `surface_ripple.gdshader` rings draw as one dark and one light concentric line.
- [ ] **0375 [P2 S] Splash crowns.** `spawn_splash_crown` particles exceed `reserve_white` and stamp a negative ring in the pigment field.
- [ ] **0376 [P2 S] Current ribbons.** The `CurrentRibbons` emitter is hidden under paint when the pigment field is on; the pigment shows the current.
- [ ] **0377 [P3 S] Pearling.** Pearl bubbles are single paper dots with no ring.
- [ ] **0378 [P3 S] Dust puffs.** Substrate dust particles are hidden under paint; the stamp of 0263 replaces them.
- [ ] **0379 [P3 S] Gas escape.** `_maybe_gas_escape` bubbles draw as a short dotted line.
- [ ] **0380 [P3 S] Rain on glass.** `_maybe_rain_on_glass` streaks become lifted vertical lines.

### 4.9 Room and backdrop

- [ ] **0381 [P1 S] Room as a pale wash.** With 0308, the room behind the tank holds two values at most. Check `bedroom_desk` and `sunny_window`.
- [ ] **0382 [P2 S] Vignette to paper.** Under paint the vignette fades toward `paper_tint`, not toward black.
- [ ] **0383 [P2 S] Window.** `world_room_builder.build_window` sky plane is a graded wash; the frame is line.
- [ ] **0384 [P2 S] City lights.** `_build_city_lights` become small warm dots with halos.
- [ ] **0385 [P2 S] Room props.** Mug, clock, books, lamp, plant: each a flat shape with a line, no interior detail.
- [ ] **0386 [P2 S] Floor caustic.** `_build_room_floor_caustic` is a pale lifted patch.
- [ ] **0387 [P3 S] Void environment.** In `void`, the background is bare paper. The tank floats on the sheet.
- [ ] **0388 [P3 S] Forest window.** `forest_window` backdrop layers reduce to three green washes of decreasing strength.
- [ ] **0389 [P3 S] Night window.** `night_window` is one indigo wash with the moon as reserved paper.
- [ ] **0390 [P3 S] Lava lamp.** `_build_room_lava_lamp` blobs stamp nothing; they render as soft saturated shapes with halos.

### 4.10 Inverts, corals, algae, eggs

- [ ] **0391 [P2 S] Shrimp.** Bodies under paint: one wash plus the eye dot. Stripes (`_build_shrimp_pattern`) keep hard edges.
- [ ] **0392 [P2 S] Snails.** Shell spiral drawn by the line of 0161; body a pale wash.
- [ ] **0393 [P2 S] Corals.** `coral.gd` forms take saturated flat washes; polyp tips (`_register_polyp_tip`) are dots of a second pigment.
- [ ] **0394 [P2 S] Anemone.** Tentacles thin toward the tips (60% density) so they dissolve into the water.
- [ ] **0395 [P2 S] Algae kinds.** `HAIR` and `BBA` are dry-brush strokes; `GSA` and `GDA` are stipple; `CYANO` is a slick dark glaze; `DIATOM` a brown wash.
- [ ] **0396 [P3 S] Microfauna.** `microfauna_swarm.gd` instances are paper flecks by day and dark flecks against lit water.
- [ ] **0397 [P3 S] Clams.** Mantle colour is the one saturated note; shell is line and pale wash.
- [ ] **0398 [P3 S] Sea cucumber and worms.** One wash, soft edge, no rim.
- [ ] **0399 [P3 S] Egg clusters.** `_spawn_egg_cluster` reads as a patch of pale dots.
- [ ] **0400 [P3 S] Review sheet.** `dev/fauna_portrait.tscn` under watercolor for shrimp, snail, clam, coral dome, anemone. Fix the weakest.
