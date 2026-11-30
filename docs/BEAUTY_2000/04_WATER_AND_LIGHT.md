# BEAUTY 2000 · Volume 04 — water and light (0601–0800)

Rules, format and guards: [README.md](README.md).

These sections apply to every look. Much water and light work has shipped (`REAL_TANK_FIDELITY_200`, `VISUAL_POLISH_200_IDEAS`, `VISUAL_DIRECTIONS_20`). Grep for the named uniform or function first; if the behaviour exists, tick the item as already shipped and move on.

## 07 · Water body and surface (0601–0700)

**Verify:** `dev/visual_capture.tscn` on the named scenario, plus `dev/water_lighting_probe.gd` or `dev/water_extinction_probe.gd` where the item changes absorption.

### 7.1 Water character presets

- [x] **0601 [P1 M] Named water presets.** `TankConfig.WATER_PRESETS`: bundles of `shallow_color`, `deep_color`, `tint_strength`, `depth_absorption`, `aerial_haze`, `turbidity_haze`, `tannin_depth_ramp`. First five: `crystal`, `tea`, `emerald`, `jade_milk`, `moonpool`. Applied through `WorldAtmosphere.apply_water_shader`.
- [x] **0602 [P1 S] Water preset picker.** A row of swatch chips in the light panel (built in `main.gd`) that applies a preset and saves it under `water/preset`.
- [x] **0603 [P2 S] Preset follows chemistry.** The preset sets the *clean* colour. Tannin, bloom and turbidity from the sim still layer on top; check `tea` on a tank with no botanicals looks intentional.
- [x] **0604 [P2 S] `spring`.** A preset with very low absorption and a faint blue-green deep colour, for iwagumi tanks.
- [x] **0605 [P2 S] `peat`.** Deep amber with strong `tannin_depth_ramp`, for `blackwater_biotope`.
- [x] **0606 [P2 S] `lagoon`.** Turquoise shallow, cobalt deep, for `reef` and `nano_reef`.
- [x] **0607 [P2 S] `glacier`.** Pale cyan with raised `aerial_haze`, pairs with `hillstream_creek`.
- [ ] **0608 [P3 S] Custom water colour.** Two colour pickers (shallow, deep) that write a `custom` preset.
- [ ] **0609 [P3 S] Scenario defaults.** Each `TANK_PRESETS` entry names a water preset.
- [x] **0610 [P3 S] Preset smoke.** Every preset key resolves and every colour has luma between 0.05 and 0.95.

### 7.2 Depth and distance

- [x] **0611 [P1 S] Hue shift with depth.** Confirm `depth_absorption` shifts hue (red lost first) and not only value. If it only darkens, add a per-channel absorption vector from `iaq_water_absorb`.
- [x] **0612 [P2 S] Far glass fade.** Objects near the back glass lose 15% saturation through `aerial_haze`; check on `standard_120g` where depth is largest.
- [x] **0613 [P2 S] Depth fog band softness.** Add a `depth_fog_band_soft` uniform so the bands in `depth_fog_bands` can have soft or hard steps.
- [x] **0614 [P2 S] Side veil balance.** `side_veil` darkens the tank ends; tune so both ends match when the camera is centred.
- [x] **0615 [P2 S] Floor bounce colour.** `floor_bounce` takes its tint from the substrate's `cap_color` so white sand lights the water from below and dark soil does not.
- [x] **0616 [P2 S] Bed attenuation.** `bed_attenuation` darkens water just above the substrate; verify it does not create a hard line at `water_floor_y`.
- [x] **0617 [P3 S] Tall tanks.** For `column_blackwater` and `round_column`, raise absorption with height so the bottom third is clearly dimmer.
- [x] **0618 [P3 S] Shallow tanks.** For `breeder_shallow`, cap absorption so the water stays bright to the floor.
- [x] **0619 [P3 S] Distance scatter at dusk.** Scale `aerial_haze` with `sunset_warmth` so evening water glows.
- [x] **0620 [P3 S] Probe line.** Add a hue-at-three-depths printout to `dev/water_extinction_probe.gd`.

### 7.3 The surface seen from the side

- [x] **0621 [P1 S] Meniscus line.** A bright 1-px line where the water meets the front glass, with a darker line just below. Check it survives the pixel quantize at 512×288.
- [x] **0622 [P2 S] Surface band thickness.** The visible underside band of the surface is at least 2 internal px at the default camera; scale with `camera_radius`.
- [x] **0623 [P2 S] Wave trains.** `wave_amplitude` and `wave2_amplitude` run at different directions; add a third low-amplitude train driven by flow speed at the surface (`iaq_flow_at`).
- [x] **0624 [P2 S] Outflow agitation.** The surface lifts and roughens locally above the filter outflow position, not uniformly.
- [x] **0625 [P2 S] Calm at night.** Lower `wave_speed` by 30% at night when the fixture is off.
- [x] **0626 [P2 S] Fixture glint.** `fixture_glint_center` and `fixture_glint_width` draw the light's reflection on the surface; it should move with camera yaw.
- [x] **0627 [P3 S] Surface specular sparkle.** `surface_spec_gain` flickers single bright pixels at wave crests; limit to about 6 visible at once.
- [ ] **0628 [P3 S] Evaporation line.** A faint dry mineral line on the glass just above the current waterline when the level has dropped (`scum_line`).
- [x] **0629 [P3 S] Floaters dent the surface.** `floater_pts` already reach the shader; add a small downward dimple and darker ring around each.
- [ ] **0630 [P3 S] Open-top vs lidded.** With a lid, lower `surface_reflection` of the room sky and add faint condensation above the waterline.

### 7.4 The surface seen from above

- [x] **0631 [P1 S] Pond palette.** In the top-down and pond views, the surface takes `room_sky_color` at grazing angles and the water colour looking straight down.
- [x] **0632 [P2 S] Ripple interference.** `pond_dimple_points[12]` produce rings; make overlapping rings add and cancel so crossing ripples form moiré.
- [x] **0633 [P2 S] Wind ruffles.** `pond_wind` adds patches of fine ripple that drift across the surface.
- [ ] **0634 [P2 S] Fish under the surface.** Fish near the surface in top-down view get a soft dark halo and a slight colour shift toward the water colour.
- [ ] **0635 [P2 S] Lily shadow.** Floating leaves cast a soft shadow on the bed in top-down view, offset by light yaw.
- [x] **0636 [P2 S] Colour spill.** `pond_color_spill` tints water around bright fish; cap it so a school of neon tetras does not turn the pond blue.
- [x] **0637 [P3 S] Surface gloss by health.** `pond_health_gloss` ties gloss to tank health; verify a healthy tank visibly gleams.
- [ ] **0638 [P3 S] Rain rings.** Under `window_weather` rain with an open top, spawn dimple points at random.
- [ ] **0639 [P3 S] Feeding rings.** Food hitting the surface spawns a ring per pellet in top-down view.
- [x] **0640 [P3 S] Wake vees.** `spawn_surface_wake_ex` draws a V behind surface swimmers; widen with speed.

### 7.5 The surface seen from below

- [x] **0641 [P1 S] Bright window overhead.** Looking up, a bright circle of sky (`tir_strength` controls the edge) with the mirrored tank outside it.
- [x] **0642 [P2 S] Mirror of the scape.** `underside_mirror` and `under_reflect` show a faint reflection of plants at low camera pitch; cap it at 25% so it never confuses the scene.
- [x] **0643 [P2 S] Under-glow.** `under_glow` brightens the underside near the fixture; shape it as an ellipse aligned with the fixture.
- [x] **0644 [P2 S] Ripple underside.** Surface ripples appear as moving bright lines on the underside.
- [ ] **0645 [P2 S] Floaters from below.** Floating plants show as dark discs with bright rims; `floater_roots.gdshader` roots catch backlight.
- [ ] **0646 [P3 S] Bubble arrival.** Bubbles reaching the surface from below flatten into a lens for 0.2 s before popping.
- [ ] **0647 [P3 S] Food from below.** Floating food is a set of dark dots with a bright meniscus ring.
- [x] **0648 [P3 S] Low-angle camera preset.** Add a `low` camera preset that looks up from near the substrate.
- [x] **0649 [P3 S] Surface film from below.** `surface_film` shows as a dull patchy layer blocking part of the bright window.
- [x] **0650 [P3 S] Night underside.** At night the underside reflects the tank's own glow only.

### 7.6 Making the current visible

- [x] **0651 [P1 S] Flow streak motes.** `flow_particles.gdshader` motes stretch along velocity above a speed threshold so the outflow jet shows as short streaks.
- [x] **0652 [P2 S] Lane motes.** `_tick_flow_lane_motes` spawns motes on streamlines; bias spawn toward the fastest 20% of cells.
- [x] **0653 [P2 S] Flow distortion.** `flow_distortion` warps water shading with the flow; raise it only where turbulence is high.
- [ ] **0654 [P2 S] Plant lean agrees.** Compare `foliage.gdshader` `flow_dir` lean with mote direction on `valli_jungle`; they must agree at the outflow.
- [ ] **0655 [P2 S] Dead spots.** Where speed is near zero for a long time, let marine snow settle and gather; the eye then reads still water.
- [ ] **0656 [P2 S] Eddy behind hardscape.** Add a slow-rotating mote cluster in the lee of large stones using `turbulence_at`.
- [ ] **0657 [P3 S] Flow overlay.** A toggle in the workspace inspector draws arrows from `TankFlowField.sample()` for aquascapers.
- [x] **0658 [P3 S] Current ribbons tuning.** `CurrentRibbons` length and alpha scale with flow speed; hide below a threshold.
- [ ] **0659 [P3 S] Fish in the jet.** Fish holding station in the outflow flutter their fins faster (visual only).
- [ ] **0660 [P3 S] Sound of flow.** `play_flow_sfx` level follows mean surface agitation.

### 7.7 Wakes, ripples, splashes

- [x] **0661 [P1 S] Ripple ring quality.** `surface_ripple.gdshader` rings: one bright crest, one dark trough, fading by radius; no solid disc.
- [ ] **0662 [P2 S] Tap ripples on the glass face.** `spawn_glass_tap_ripples` rings spread on the glass plane from the tap point and reflect once off the frame.
- [ ] **0663 [P2 S] Splash crown shape.** `spawn_splash_crown`: 8–12 droplets in a ring, each on a ballistic arc, then secondary rings where they land.
- [ ] **0664 [P2 S] Feeding boil.** `spawn_feeding_boil`: overlapping small rings and a brief raised patch.
- [ ] **0665 [P2 S] Jump splash.** A fish breaking the surface makes a column, a crown and three widening rings.
- [ ] **0666 [P2 S] Underwater wake.** Fast fish leave a short trail of 3–5 fading motes behind the tail.
- [ ] **0667 [P3 S] Bubble pop rings.** Each surfacing bubble spawns one small ring (pooled through `_acquire_ripple_ring`).
- [ ] **0668 [P3 S] Snail at the surface.** A snail on the surface film makes a slow tiny dimple.
- [ ] **0669 [P3 S] Ripple pool cap.** Confirm the ripple pool never visibly drops rings during a feeding frenzy; raise the cap or fade oldest first.
- [x] **0670 [P3 S] Ripple colour.** `_set_surface_ripple_color` takes the light colour by day and moon colour at night.

### 7.8 Chemistry you can see

- [ ] **0671 [P1 S] Clear after a water change.** For 60 s after a water change, lower `turbidity_haze` and raise sparkle so the tank visibly looks fresh, then ease back.
- [ ] **0672 [P2 S] Tannin gradient.** `tannin_depth_ramp` makes tea colour stronger at depth; near botanicals add a local stronger tint.
- [ ] **0673 [P2 S] Green water.** An algae bloom tints toward green with rising `bloom_haze`; fish become silhouettes at distance.
- [ ] **0674 [P2 S] Bacterial bloom.** `bacterial_bloom` gives milky white haze; lights get soft halos.
- [ ] **0675 [P2 S] Protein film.** `protein_film` shows an oily rainbow sheen on the surface in patches that break when a fish gulps.
- [ ] **0676 [P2 S] Thermal seam.** `thermal_seam` shows a faint shimmering line at `thermal_seam_y` when the tank is stratified.
- [ ] **0677 [P3 S] Heater shimmer.** `heater_shimmer` rises as a narrow plume from `heater_world_pos`.
- [ ] **0678 [P3 S] CO2 mist.** Fine bubbles from a diffuser drift with the flow as a pale haze.
- [ ] **0679 [P3 S] Medication tint.** If a treatment exists in the sim, tint the water faintly blue or yellow while active.
- [ ] **0680 [P3 S] Turbidity cone.** `turbidity_cone` makes the fixture's beam visible in cloudy water.

### 7.9 Vessel-specific water

- [ ] **0681 [P2 S] Sphere lensing cue.** In `fishbowl`, magnify the centre 4% and compress the edges in the `_build_sphere_water` shading.
- [ ] **0682 [P2 S] Cylinder edge darkening.** In `round_column`, darken the water toward the left and right silhouette edges.
- [ ] **0683 [P2 S] Hex facets.** In `hex_pan`, each face has a slightly different water brightness by view angle.
- [ ] **0684 [P2 S] Rimless edge.** `rimless_60p`: the water edge at the top of the glass is a clean bright line with no frame.
- [ ] **0685 [P3 S] Bowl surface ellipse.** The surface ellipse in the fishbowl has a bright near edge and a dark far edge.
- [ ] **0686 [P3 S] Tall-column bubbles.** Bubbles in tall tanks grow slightly as they rise.
- [ ] **0687 [P3 S] Nano tanks.** `nano_5g`: larger relative meniscus and surface curvature.
- [ ] **0688 [P3 S] Long tanks.** `long_20g`, `standard_120g`: water colour varies slightly along the length with distance from the fixture.
- [ ] **0689 [P3 S] `edge_radius`.** Rounded-corner tanks show a brighter vertical line at each corner.
- [ ] **0690 [P3 S] Vessel sheet.** One capture per `VESSEL_PRESETS` entry under `output/` for review.

### 7.10 Controls and QA

- [ ] **0691 [P2 S] Water tab.** Group water preset, clarity, wave height and surface sparkle in one section of the light panel.
- [ ] **0692 [P2 S] Clarity slider.** One slider scales `turbidity_haze`, `aerial_haze` and `depth_fog` together as a cosmetic bias on top of the sim.
- [ ] **0693 [P2 S] Wave slider.** One slider for `wave_amplitude`; zero gives a mirror-flat surface.
- [ ] **0694 [P2 S] Uniform ledger.** New water uniforms are registered with `ShaderUniformLedger`.
- [ ] **0695 [P2 S] Potato path.** Each new water feature is gated by `shader_perf_tier` so tier 2 cost does not rise.
- [ ] **0696 [P2 S] Probe after change.** Run `dev/water_lighting_probe.gd` after the section and record numbers in the commit.
- [ ] **0697 [P3 S] Reduced motion.** Wave trains and sparkle slow under reduced motion.
- [ ] **0698 [P3 S] Photo boost.** `begin_screenshot_boost` raises wave detail for the shot.
- [ ] **0699 [P3 S] Water in thumbnails.** Menu thumbnails use the tank's water preset colour.
- [ ] **0700 [P3 S] Review sheet.** Five scenarios × day and night after the section.

## 08 · Caustics, rays and light (0701–0800)

**Verify:** `dev/visual_capture.tscn`, `dev/lighting_controls_capture.tscn` and `dev/god_ray_mask_probe.gd` as relevant.

### 8.1 Caustic pattern

- [ ] **0701 [P1 M] Better baked caustics.** `baked_caustics.gd` builds a 64² texture. Raise to 128² on tier 0 and generate it from two crossed wave trains so lines form closed cells with bright nodes.
- [ ] **0702 [P1 S] Two-layer parallax.** Sample the baked texture twice at different scales and speeds and take the minimum, so the web tightens and loosens.
- [ ] **0703 [P2 S] Caustics follow the surface.** `wave_coupling` ties caustics to wave amplitude; make a mirror-flat surface produce almost none.
- [ ] **0704 [P2 S] Chromatic edges.** Offset the red and blue caustic samples by half a texel for a faint rainbow fringe on white sand. Tier 0 only.
- [ ] **0705 [P2 S] Agitation zones.** Caustics are busier under the filter outflow and calmer in still corners (scale by surface flow speed).
- [ ] **0706 [P2 S] Focus with depth.** Caustics are sharpest at mid-depth and softer at the surface and deep floor.
- [ ] **0707 [P3 S] Caustic beat.** `caustic_beat_pulse` ties to music; make sure it defaults to a subtle value.
- [ ] **0708 [P3 S] Pattern seed per tank.** Each tank's caustic phase starts from its seed.
- [ ] **0709 [P3 S] Reduced motion.** Caustic speed × 0.4 under reduced motion.
- [ ] **0710 [P3 S] Bake time.** Print bake ms; keep it off the first frame.

### 8.2 Caustics on things

- [ ] **0711 [P1 S] On fish backs.** `aquatic_caustic_intensity` on fauna lights only upward-facing voxels; confirm the belly never gets caustics.
- [ ] **0712 [P2 S] On leaves.** Broad leaves (`anubias`, `amazon_sword`) catch moving light patches; fine stems do not.
- [ ] **0713 [P2 S] On hardscape.** Stone tops catch caustics; vertical faces get stretched streaks.
- [ ] **0714 [P2 S] On the back glass.** `caustic_band` near the surface on the back pane.
- [ ] **0715 [P2 S] On the room.** `_build_room_floor_caustic` projects moving light onto the desk; make it wobble with the same phase as the tank.
- [ ] **0716 [P2 S] Canopy shade.** `canopy_density_tex` blocks caustics under dense plants; edges of the shade are soft.
- [ ] **0717 [P3 S] Floater shade.** Floating plants cut holes in the caustic web on the bed.
- [ ] **0718 [P3 S] Fish shadow in caustics.** A fish passing overhead dims caustics below it through `blob_shadow_points`.
- [ ] **0719 [P3 S] Caustics on bubbles.** Large bubbles flash when they cross a bright caustic line.
- [ ] **0720 [P3 S] Night caustics.** Under moonlight, caustics are faint, blue and slower.

### 8.3 God rays

- [ ] **0721 [P1 S] Ray count and width.** `_add_god_ray_beam`: vary beam width ±40% and spacing irregularly so rays look natural, not like a comb.
- [ ] **0722 [P2 S] Rays follow light yaw.** Beams tilt with `light_yaw` and `light_pitch`.
- [ ] **0723 [P2 S] Shaft streaks.** `shaft_streaks` adds fine lines within a beam; tie their speed to surface wave speed.
- [ ] **0724 [P2 S] Occlusion by plants.** `canopy_density_tex` and `occluders` break rays under canopy; verify `_smooth_god_ray_occluders` avoids popping.
- [ ] **0725 [P2 S] Dust in beams.** `dust_mote_density` shows motes only inside beams; raise slightly in old tanks with more mulm.
- [ ] **0726 [P2 S] Rays in cloudy water.** Beam strength rises with turbidity (more scatter) up to a cap.
- [ ] **0727 [P3 S] Golden-hour rays.** `sunset_warmth` tints beams amber and lowers their angle.
- [ ] **0728 [P3 S] Moon rays.** One or two faint cool beams at night with moonlight on.
- [ ] **0729 [P3 S] Rays end softly.** `depth_dissipation` fades beams before the substrate unless the water is very clear.
- [ ] **0730 [P3 S] Ray toggle and slider.** Confirm `light_volumetric` has a strength slider, not only a toggle.

### 8.4 Fixture and beam

- [ ] **0731 [P1 S] Fixture kinds look different.** For each `_light_fixture_kind`, the beam footprint on the bed differs (bar: long ellipse; pendant: round pool; clip spot: small hard circle).
- [ ] **0732 [P2 S] Beam edge.** `iaq_beam_cone` falloff has a soft penumbra; no hard cutoff line on the substrate.
- [ ] **0733 [P2 S] Housing glow.** `_sync_fixture_housing_glow` makes the fixture's diffuser the brightest thing in frame when on.
- [ ] **0734 [P2 S] Spill on the rim.** Light from the fixture catches the top glass rim (`rim_brightness`) nearest it.
- [ ] **0735 [P2 S] Fixture ghost.** `fixture_ghost` in `glass.gdshader` reflects the fixture on the front pane; keep it faint and tie it to camera pitch.
- [ ] **0736 [P3 S] Dimming curve.** Sunrise and sunset ramps ease (`TRANS_SINE`), with warm colour at low power.
- [ ] **0737 [P3 S] Two accent lights.** `iaq_accent1` / `iaq_accent2` get distinct default tints (one warm, one cool) in `_update_accent_lights`.
- [ ] **0738 [P3 S] Light drag handle.** `set_light_highlight` shows a soft ring when hovering the movable light.
- [ ] **0739 [P3 S] Light height changes spread.** Raising `light_height` widens and dims the pool visibly.
- [ ] **0740 [P3 S] Fixture reflection in water surface.** Ties to 0626.

### 8.5 New lighting presets

- [ ] **0741 [P1 S] `dawn_mist`.** Add to `LIGHTING_PRESETS`: low warm key, high haze, long rays.
- [ ] **0742 [P2 S] `noon_spring`.** Hard top light, strong caustics, clear water.
- [ ] **0743 [P2 S] `overcast`.** Soft even light, no rays, low contrast.
- [ ] **0744 [P2 S] `candle`.** One warm accent beside the tank, deep shadows.
- [ ] **0745 [P2 S] `aurora`.** Slow green-violet colour drift on the accent lights at night.
- [ ] **0746 [P2 S] `deep_blue`.** Actinic blue key for reef tanks; corals fluoresce (see 1281).
- [ ] **0747 [P3 S] `gallery`.** Neutral white key, dark room, strong vignette.
- [ ] **0748 [P3 S] `greenhouse`.** Bright diffuse top light with warm bounce and visible condensation.
- [ ] **0749 [P3 S] `streetlight`.** Sodium-orange light through the window at night.
- [ ] **0750 [P3 S] Preset thumbnails.** `dev/lighting_controls_capture.tscn` renders one thumbnail per preset for the panel.

### 8.6 Colour of light and shadow

- [ ] **0751 [P1 S] Coloured shadows.** In `fauna_mm_common.gdshaderinc` and `foliage.gdshader`, shade toward `iaq_water_body` colour instead of toward black.
- [ ] **0752 [P2 S] Warm key, cool fill.** Default daytime: key slightly warm, ambient slightly cool. Check `ambient_floor` tint.
- [ ] **0753 [P2 S] Bounce from substrate.** `iaq_scatter_light` tints undersides with the substrate colour.
- [ ] **0754 [P2 S] Plant bounce.** Dense green planting adds a faint green fill to nearby fish undersides.
- [ ] **0755 [P2 S] `light_spectrum`.** The spectrum setting shifts plant greens and fish reds differently (a spectrum-weighted tint), not one global tint.
- [ ] **0756 [P3 S] Tint picker presets.** `light_tint_rgb` gains six named swatches (daylight, warm white, plant pink, actinic, moon, amber).
- [ ] **0757 [P3 S] Shadow depth at noon vs dusk.** Shadows are short and soft at noon, long and warm-edged at dusk.
- [ ] **0758 [P3 S] Rim from backlight.** `iaq_backlight` rims fish and leaves under `backlit_jungle`; cap the rim at 1 px in the pixel look.
- [ ] **0759 [P3 S] Room light spill.** `iaq_room_light` from `ENVIRONMENT_PRESETS` adds a faint side fill matching the room's lamp colour.
- [ ] **0760 [P3 S] Probe.** `dev/lighting_response_probe.gd` prints mean hue of lit and shadow sides.

### 8.7 Night and moon

- [ ] **0761 [P1 S] Night is blue, not black.** Minimum scene luma at night stays above the palette's second-darkest entry in the water region.
- [ ] **0762 [P2 S] Moon phase.** Moon brightness follows a 29-day phase from the real date or tank age; `moonlight_intensity` is the cap.
- [ ] **0763 [P2 S] Moon pool.** A soft cool pool of light on the substrate that drifts across the tank over the night.
- [ ] **0764 [P2 S] Eye shine.** Add a `nocturnal` genome flag for catfish, loaches and the bichir-like species; those fish get a 1-px eye glint at night when the camera is roughly in line with the light.
- [ ] **0765 [P2 S] Bioluminescence.** `bioluminescence` / `biolum_color` voxels glow and light motes nearby.
- [ ] **0766 [P2 S] Room at night.** City lights, lamp and clock glow in the room region are the warm counterpoint.
- [ ] **0767 [P3 S] Lights-out fade.** When the fixture goes off, the tank cools over 20 s, with the diffuser afterglow for 2 s.
- [ ] **0768 [P3 S] Night motes.** Marine snow at night catches moonlight as occasional glints.
- [ ] **0769 [P3 S] Sleeping fish dim.** Sleeping fish desaturate 15% (visual only), restoring on wake.
- [ ] **0770 [P3 S] Dawn first light.** The first minute of dawn lights only the top third of the tank.

### 8.8 Glow and bloom

- [ ] **0771 [P1 S] Bloom shape.** The post bloom in `palette_quantize.gdshader` (`bloom_threshold`, `bloom_strength`) uses a wider two-ring kernel so glows are round, not square.
- [ ] **0772 [P2 S] Glow keeps hue.** `selective_glow` adds the source's hue, not white.
- [ ] **0773 [P2 S] Emissive materials.** `VoxelMat.make_emissive` voxels exceed the bloom threshold by a set margin so they always glow.
- [ ] **0774 [P2 S] Fixture halo.** A soft halo around the diffuser visible against a dark room.
- [ ] **0775 [P2 S] Bubble glints.** `emissive_boost` on bubbles triggers a 1-px bloom at night under the light.
- [ ] **0776 [P3 S] Glow in fog.** Bloom radius grows with `turbidity_haze`.
- [ ] **0777 [P3 S] No bloom on white sand.** Raise the threshold locally for low-saturation bright substrate so the bed does not smear.
- [ ] **0778 [P3 S] Lava lamp and clock.** Room emissives bloom softly.
- [ ] **0779 [P3 S] Photo-mode bloom.** `PHOTO_MODE_GRADE` raises bloom slightly for the shot.
- [ ] **0780 [P3 S] Bloom off switch.** Confirm strength 0 fully skips the kernel taps.

### 8.9 Shadows and occlusion

- [ ] **0781 [P1 S] Contact shadows everywhere.** `contact_ao_points` under stones, wood and ornaments: every object touching the bed has a dark seat.
- [ ] **0782 [P2 S] Fish shadows on the bed.** `blob_shadow_points` shadows scale and soften with height above the bed; fade out above 60% tank height.
- [ ] **0783 [P2 S] Shadow direction.** Blob shadows offset by light yaw and pitch.
- [ ] **0784 [P2 S] Plant self-shade.** `_apply_baked_self_occlusion` darkens inner leaves; confirm outer leaves are not darkened.
- [ ] **0785 [P2 S] Occluder texture.** `iaq_occluder_tex` shades water under large hardscape; soften its edges by one texel.
- [ ] **0786 [P2 S] Cave darkness.** Interiors of `cave_mouth` and arches are visibly darker with a cool tint.
- [ ] **0787 [P3 S] Shadow calm.** `shadow_calm` reduces caustics in shadow; check the transition is smooth.
- [ ] **0788 [P3 S] Shadow on back glass.** Tall plants cast a faint shadow on the back pane under a front-biased light.
- [ ] **0789 [P3 S] Shadows in top-down.** Fish shadows are the main depth cue in pond view; make them 20% stronger there.
- [ ] **0790 [P3 S] School shadow.** A dense school casts one merged soft shadow.

### 8.10 Light panel and QA

- [ ] **0791 [P2 S] Preset cards.** Lighting presets shown as thumbnail cards (0750) instead of a dropdown.
- [ ] **0792 [P2 S] Before/after hold.** Hold a key to see the previous lighting while tuning.
- [ ] **0793 [P2 S] Time scrubber.** A slider in the light panel scrubs `day_phase` for preview without changing the clock.
- [ ] **0794 [P2 S] Per-preset smoke.** Every `LIGHTING_PRESETS` key applies without error and sets energy within bounds.
- [ ] **0795 [P2 S] Light + look matrix.** Capture three lighting presets × three looks; fix clashes.
- [ ] **0796 [P3 S] Kelvin label.** Show an approximate colour temperature beside the warmth slider.
- [ ] **0797 [P3 S] Plant-growth hint.** A small leaf icon shows whether current light suits the planted species (visual hint only).
- [ ] **0798 [P3 S] Cost.** `dev/subsystem_cost_probe.tscn` before and after this section.
- [ ] **0799 [P3 S] Accessibility.** Photosensitivity: no light change exceeds a set luma delta per 100 ms outside player action.
- [ ] **0800 [P3 S] Review sheet.** All lighting presets on `valli_jungle` under `output/`.
