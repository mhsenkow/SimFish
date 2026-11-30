# BEAUTY 2000 · Volume 05 — suspended matter, bubbles, glass, room (0801–1000)

Rules, format and guards: [README.md](README.md). Grep for the named function or uniform first; tick as already shipped if the behaviour exists.

## 09 · Suspended matter, bubbles, particles (0801–0900)

**Verify:** `dev/visual_capture.tscn` close angle; for counts and cost, `dev/subsystem_cost_probe.tscn`.

### 9.1 Marine snow and motes

- [x] **0801 [P1 S] Three sizes of mote.** The `MarineSnow` emitter in `aquarium_visuals.gd` uses one size. Split into fine (70%), medium (25%) and rare large flakes (5%) with different fall speeds.
- [x] **0802 [P1 S] Motes light up in beams.** `mote.gdshader` `glint` rises inside the fixture cone (`iaq_beam_cone`) and falls to near zero outside, so dust is seen only where light is.
- [x] **0803 [P2 S] Depth shading.** `shade_level` between `water_top` and `water_floor`: motes near the floor are dimmer and bluer.
- [x] **0804 [P2 S] Density by tank state.** `sync_snow_density` ties count to mulm and feeding; a spotless tank has a few, a mature tank has many.
- [x] **0805 [P2 S] Tumble.** Large flakes rotate slowly and flash once per turn.
- [x] **0806 [P2 S] Settle and rest.** Flakes that reach the bed rest for a few seconds before fading, building a faint dusting in still areas.
- [x] **0807 [P3 S] Near-lens motes.** Two or three large, soft, out-of-focus motes close to the camera in photo mode.
- [x] **0808 [P3 S] Colour by biotope.** Blackwater motes are amber; reef motes are white; planted motes are pale green-grey.
- [x] **0809 [P3 S] Night motes.** Counts drop by half at night; remaining motes glint under the moon.
- [x] **0810 [P3 S] Reduced motion.** Mote fall speed and tumble slow under reduced motion.

### 9.2 Bubble look

- [x] **0811 [P1 S] Bubble anatomy.** `bubble.gdshader`: dark lower rim, bright upper-left `highlight` dot, transparent centre. At 3 px a bubble is ring plus dot.
- [x] **0812 [P2 S] Size classes.** Fine fizz (1 px), small (2–3 px), large wobbling (5+ px). Large bubbles are rare and draw the eye.
- [x] **0813 [P2 S] Tint by light.** `bubble_color` takes the fixture tint by day and moon tint at night.
- [x] **0814 [P2 S] Oxygen tint.** `o2_tint` shifts pearling bubbles slightly warm so they differ from airstone bubbles.
- [ ] **0815 [P2 S] Shadow.** `shadow_strength` gives large bubbles a faint shadow dot on nearby surfaces.
- [x] **0816 [P2 S] Refraction cue.** Large bubbles show an inverted bright crescent at the bottom.
- [x] **0817 [P3 S] Clustered foam.** Bubbles collecting at the surface along the glass form a short line of foam that pops over a few seconds.
- [x] **0818 [P3 S] Stuck bubbles.** A few bubbles cling to leaves and glass after a water change, then release one by one.
- [x] **0819 [P3 S] Bubble under leaf.** Bubbles trapped under broad leaves gather and escape together.
- [x] **0820 [P3 S] Night glow.** `emissive_boost` at night under a lit fixture.

### 9.3 Bubble motion

- [x] **0821 [P1 S] Rise profile.** `flow_bubbles.gdshader` `rise_speed` grows with bubble size; small bubbles rise slowly and straight, large ones fast with wobble.
- [x] **0822 [P2 S] Wobble path.** `wobble` and `wobble_rate`: zig-zag or helical path for bubbles above 4 px.
- [x] **0823 [P2 S] Carried by flow.** Bubbles drift with `iaq_flow_at` sideways, more for small bubbles.
- [x] **0824 [P2 S] Column shape.** `_emit_rising_bubbles` column widens with height (a cone, not a cylinder).
- [x] **0825 [P2 S] Pulsed airstone.** Emission in short bursts with gaps, not a constant stream.
- [x] **0826 [P2 S] Pop at the surface.** `_spawn_surface_pop_emitter`: a ring and two or three droplets per large bubble.
- [ ] **0827 [P3 S] Merge.** Two near bubbles of similar size occasionally merge into one larger.
- [ ] **0828 [P3 S] Fish through the column.** A fish swimming through the column scatters bubbles sideways for a moment.
- [x] **0829 [P3 S] Turbulence curve.** `_bubble_turbulence_curve` peaks at mid-height.
- [ ] **0830 [P3 S] Filter cavitation.** `_maybe_filter_cavitation` emits a short burst of fine fizz, rarely.

### 9.4 Pearling

- [x] **0831 [P1 S] Pearls on leaves.** Before release, a pearl sits on the leaf as a bright dot for 1–3 s (through the pool in `_ensure_pearling_pool`).
- [ ] **0832 [P2 S] Streams from cut stems.** A trimmed stem emits a fine fast stream for a minute.
- [x] **0833 [P2 S] Peak at midday.** Pearling rate follows light and CO2; nothing at night.
- [x] **0834 [P2 S] Pearls catch light.** Pearls in a beam flash as they rise.
- [x] **0835 [P2 S] Species differences.** `riccia` and mosses hold many pearls; broad leaves release large single bubbles.
- [x] **0836 [P3 S] Carpet sparkle.** A healthy carpet at noon shows scattered pearl glints across its surface.
- [x] **0837 [P3 S] Brush release.** `_release_brush_bubbles` when a fish brushes a plant: a small burst.
- [x] **0838 [P3 S] Pearl sound.** Very quiet high ticks through `play_bubble_sfx`, rate-limited.
- [x] **0839 [P3 S] Pool cap.** `claim_pearling_emitter` never starves hero plants near the camera; prioritize by screen size.
- [x] **0840 [P3 S] Photo boost.** More pearls during `begin_screenshot_boost`.

### 9.5 Food

- [x] **0841 [P1 S] Flake flutter.** Flakes rock side to side as they sink, showing edge then face (two colours).
- [x] **0842 [P2 S] Pellet plunge.** Pellets sink straight with a tiny bubble trail for the first second.
- [x] **0843 [P2 S] Float then sink.** Food floats, darkens as it soaks, then sinks.
- [x] **0844 [P2 S] Crumbs.** A bite leaves two or three crumbs that drift with the flow.
- [x] **0845 [P2 S] Colour by subtype.** Each feed subtype (`_set_feed_subtype`) has its own colour and shape.
- [x] **0846 [P2 S] Feed vfx.** `_play_feed_vfx`: a pinch gesture — a small burst of particles from above the surface.
- [x] **0847 [P3 S] Wafer.** Sinking wafers land flat and soften at the edges over time.
- [x] **0848 [P3 S] Live food.** Brine shrimp or daphnia as tiny hopping specks that swim.
- [x] **0849 [P3 S] Leftovers fade.** Uneaten food greys before becoming waste.
- [x] **0850 [P3 S] Surface film from food.** Heavy feeding leaves a brief oily patch (ties to `protein_film`).

### 9.6 Detritus and mulm

- [x] **0851 [P1 S] Mulm looks soft.** `_spawn_mulm_layer` voxels use low-contrast warm browns in two tones so mulm reads as fluff, not gravel.
- [x] **0852 [P2 S] Mulm gathers.** Mulm accumulates in low-flow corners and behind hardscape.
- [x] **0853 [P2 S] Disturbance puffs.** A fish digging lifts a small cloud that settles (`spawn_substrate_dust`).
- [x] **0854 [P2 S] Waste variety.** `waste_particle_batch.gd` particles vary in length and colour by species diet.
- [ ] **0855 [P2 S] Leaf litter.** Fallen leaves on the bed in blackwater tanks curl and darken over days.
- [x] **0856 [P3 S] Detritus worms.** Rare thin wriggles in old mulm (ties to `wriggle_worm.gd`).
- [x] **0857 [P3 S] Shrimp sorting.** Shrimp feeding on mulm kick up fine specks.
- [ ] **0858 [P3 S] Vacuum effect.** If a gravel-vac action exists, mulm lifts in a column and vanishes.
- [x] **0859 [P3 S] Biofilm patches.** `biofilm_patch.gd` sheets have soft irregular edges.
- [ ] **0860 [P3 S] Clean vs lived-in.** Capture a day-1 tank and a day-60 tank; the difference should be visible and pleasant.

### 9.7 Living specks

- [x] **0861 [P1 S] Microfauna motion.** `microfauna_swarm.gd` morphs move in their own way: copepods hop, daphnia bob, worms wriggle.
- [x] **0862 [P2 S] Swarm near light.** Swarms gather near the glass on the lit side.
- [x] **0863 [P2 S] Swarm scatter.** A passing fish parts the swarm.
- [x] **0864 [P2 S] Glints.** One in ten specks flashes when turning.
- [x] **0865 [P2 S] Colour.** Pale by day, dark against bright water (pick by local background luma estimate from depth).
- [x] **0866 [P3 S] Seed motes.** `seed_mote_dynamics.gd` motes spin slowly and catch light.
- [x] **0867 [P3 S] Fry clouds.** Newborn fry move as a tight shimmering cluster near cover.
- [x] **0868 [P3 S] Snail eggs.** `snail_egg.gd` clutches are translucent with visible dots.
- [x] **0869 [P3 S] Hydra.** `hydra_fresh` tentacles sway and contract when touched.
- [x] **0870 [P3 S] Macro mode.** In photo macro mode, raise microfauna visibility.

### 9.8 Disturbance and dust

- [x] **0871 [P2 S] Sand puffs by material.** Dust colour and hang time by `CellMaterial`: sand falls fast and pale; soil hangs dark and long.
- [x] **0872 [P2 S] Cory snuffle.** Bottom feeders leave a trail of tiny puffs.
- [x] **0873 [P2 S] Planting puff.** Placing a plant kicks up a ring of dust.
- [x] **0874 [P2 S] Sculpt dust.** `terrain_raise_brush` and `terrain_dig_brush` raise a cloud that drifts with the flow.
- [x] **0875 [P2 S] Landing puff.** Sinking objects make a small puff on landing.
- [x] **0876 [P3 S] Tail slap.** A startled fish near the bed leaves a puff.
- [x] **0877 [P3 S] Snail trail.** `spawn_snail_slime` trails are faintly glossy and fade over minutes.
- [x] **0878 [P3 S] Gas pockets.** `_maybe_gas_escape` from deep substrate: a single large bubble and a puff.
- [x] **0879 [P3 S] Dust in light.** Dust clouds brighten in the beam.
- [ ] **0880 [P3 S] Dust settles on leaves.** A faint dulling of leaves near a big disturbance for 10 s.

### 9.9 Magic

- [x] **0881 [P1 M] Glimmer event.** A rare, quiet event (`World.spawn_glimmer`): for 20 s at golden hour, 20–30 warm motes rise slowly through the tank and fade. Triggered at most once per real hour when tank health is high.
- [x] **0882 [P2 S] Growth sparkle.** `_spawn_growth_sparkle` on a new leaf: three tiny rising sparks, not a burst.
- [x] **0883 [P2 S] Scale glitter.** When a school turns together, two or three single-pixel flashes drift behind them.
- [x] **0884 [P2 S] Birth shimmer.** A soft ring of light motes where fry are born.
- [x] **0885 [P2 S] Petal fall.** When an emergent plant flowers, a petal occasionally drops to the surface and floats.
- [x] **0886 [P2 S] Night plankton.** On new-moon nights, faint blue specks light when a fish passes (bioluminescent wake).
- [x] **0887 [P3 S] First-light dust.** At dawn, dust in the first beam is briefly golden.
- [ ] **0888 [P3 S] Rain sparkle.** With rain at the window, tiny highlights run along the surface.
- [x] **0889 [P3 S] Anniversary.** On a tank's day-100, a single slow ring of light crosses the tank.
- [x] **0890 [P3 S] Toggle.** A "Quiet magic" setting (on by default) controls 0881–0889; off under reduced motion.

### 9.10 Budgets

- [ ] **0891 [P1 S] Particle budget table.** Add each emitter's max count per tier to `docs/MOTION_BUDGET.md`.
- [ ] **0892 [P2 S] Emitter LOD.** Emitters outside the camera frustum or behind dense planting halve their amount.
- [ ] **0893 [P2 S] Battery saver.** `_apply_battery_saver_visuals` halves ambient emitters.
- [ ] **0894 [P2 S] Photo boost list.** Document which emitters `begin_screenshot_boost` raises.
- [ ] **0895 [P2 S] Cost probe.** `dev/subsystem_cost_probe.tscn` before and after the section.
- [ ] **0896 [P2 S] Smoke.** Emitters build and free without leaks on tank switch.
- [ ] **0897 [P3 S] Pixel look sizes.** No particle smaller than one internal pixel.
- [ ] **0898 [P3 S] Watercolor cross-check.** Re-run 0371–0380 after this section.
- [ ] **0899 [P3 S] Settings.** One "Particles" slider scaling ambient emitters 0–150%.
- [ ] **0900 [P3 S] Review clip.** `dev/look_clip.gd` of a feeding to check all particles together.

## 10 · Glass, reflections, room, backdrop (0901–1000)

**Verify:** `dev/inspect.tscn` four angles through `scripts/dev_run.sh`; `dev/footprint_probe.gd` when geometry changes.

### 10.1 Panes

- [ ] **0901 [P1 S] Glass is felt, not seen.** `glass.gdshader` `face_veil` at default should be invisible head-on and show only at grazing angles.
- [ ] **0902 [P1 S] Edge thickness.** Pane edges show a green-tinted thickness line (`edge_glow`) at the corners and top.
- [ ] **0903 [P2 S] Corner refraction.** At front corners, the scene behind shifts by a few pixels (`corner_ghost`), suggesting thick glass.
- [ ] **0904 [P2 S] Chroma fringe.** `chroma_fringe` at pane edges, tier 0 only, 1 px.
- [ ] **0905 [P2 S] Shape bands.** `shape_band` gives cylinder and sphere vessels a soft vertical highlight band that moves with camera yaw.
- [ ] **0906 [P2 S] Back pane.** The back glass is slightly darker and bluer than the sides so depth is readable.
- [ ] **0907 [P3 S] Low-iron option.** A "Crystal glass" toggle removes the green edge tint.
- [ ] **0908 [P3 S] Scratches.** Very faint fine scratches catching the fixture light, on old tanks only.
- [ ] **0909 [P3 S] Acrylic option.** Bowed panels and warmer edge colour for an acrylic vessel style.
- [ ] **0910 [P3 S] Glass in top-down.** Panes are thin bright lines from above.

### 10.2 Reflections

- [ ] **0911 [P1 S] Internal side reflection.** `screen_reflection` on side panes mirrors nearby fish faintly; cap at 20% and fade with distance from the pane.
- [ ] **0912 [P2 S] Fish notice.** Ties to `fauna_reflection.gdshaderinc`: a reflected fish near the glass is dimmer and slightly desaturated.
- [ ] **0913 [P2 S] Room reflection at night.** With a dark room and lit tank, the front glass shows nothing; with a lit room and dark tank, it faintly reflects the room (`room_reflection_flip`).
- [ ] **0914 [P2 S] Window reflection.** A soft bright rectangle from the room window on the front pane when the environment has a window.
- [ ] **0915 [P2 S] Sparkle.** `sparkle` glints run along the top rim as the camera orbits.
- [ ] **0916 [P3 S] Reflection of the keeper.** Optional: a very faint dark silhouette on the front glass when the cursor is idle and the room is lit. Off by default.
- [ ] **0917 [P3 S] Surface reflection of the fixture.** Covered by 0626; link behaviour so both agree.
- [ ] **0918 [P3 S] Floor reflection.** The stand top or desk shows a faint blurred reflection of the tank's base glow.
- [ ] **0919 [P3 S] Reflection strength slider.** `reflection_strength` exposed in the render panel.
- [ ] **0920 [P3 S] Probe.** `dev/fauna_reflection_probe.gd` after changes.

### 10.3 Life on the glass

- [ ] **0921 [P1 S] Algae film pattern.** `green_dust` grows in soft patches from the corners and waterline inward, not uniformly.
- [ ] **0922 [P2 S] Graze tracks.** `graze_tracks` from snails and otocinclus leave clean meandering paths in the film.
- [ ] **0923 [P2 S] Wipe.** `wipe_glass_dust` clears a swath that follows the cursor with a slightly wet edge.
- [ ] **0924 [P2 S] Condensation.** `condensation` beads above the waterline on lidded tanks, with occasional runs (`condensation_lower`).
- [ ] **0925 [P2 S] Salt creep.** `salt_creep` on reef tanks: white crust at the rim.
- [ ] **0926 [P2 S] Mineral streaks.** `_add_mineral_streak` below the waterline line on old tanks.
- [ ] **0927 [P3 S] Fingerprints.** `fingerprint_strength` after many glass taps; fades after a wipe.
- [ ] **0928 [P3 S] Biofilm iridescence.** `biofilm_iridescence` shows only at grazing angles.
- [ ] **0929 [P3 S] Spot algae.** Hard green dots (`GSA`) on the glass in high-light tanks.
- [ ] **0930 [P3 S] Clean-glass sparkle.** For 30 s after a wipe, the glass has extra sparkle.

### 10.4 Rim, seams, stand

- [ ] **0931 [P1 S] Rim highlight.** `_add_open_top_rim` and `_add_glass_rim_bevels`: a continuous bright line along the top edges.
- [ ] **0932 [P2 S] Silicone seams.** `_add_glass_silicone_seams`: thin, slightly irregular, darker at the bottom corners.
- [ ] **0933 [P2 S] Base trim.** `_add_black_base_trim`: a slim dark base with a soft highlight on its top edge.
- [ ] **0934 [P2 S] Stand materials.** `_build_tank_stand` / `_spawn_stand`: wood grain, painted, or metal frame variants chosen by environment preset.
- [ ] **0935 [P2 S] Stand shadow.** The tank casts a soft shadow onto the stand top and the stand onto the floor.
- [ ] **0936 [P3 S] Braced rim.** A framed-tank option with a black plastic rim for the `standard_*` vessels.
- [ ] **0937 [P3 S] Lid.** A glass lid with a hinge line and condensation.
- [ ] **0938 [P3 S] Cable.** One tidy cable from the fixture and filter down behind the stand.
- [ ] **0939 [P3 S] Cloche.** `_build_glass_cloche` gets a knob highlight.
- [ ] **0940 [P3 S] Footprint probe.** Run `dev/footprint_probe.gd` after any change here.

### 10.5 Equipment

- [ ] **0941 [P1 S] Equipment is tidy.** `_build_filter_aerator` and `_build_heater` use a consistent dark-grey palette with one small coloured accent (indicator light).
- [ ] **0942 [P2 S] Heater light.** A small orange light when heating.
- [ ] **0943 [P2 S] Filter intake.** `_emit_filter_intake_stream` pulls nearby motes toward it visibly.
- [ ] **0944 [P2 S] Outflow ripple.** `_emit_filter_outflow` makes a steady surface ripple fan.
- [ ] **0945 [P2 S] Lily pipes.** A glass inflow/outflow option for planted tanks, nearly invisible.
- [ ] **0946 [P2 S] Hide equipment in photos.** `_apply_equipment_in_frame` has a photo-mode option to hide gear.
- [ ] **0947 [P3 S] Airstone.** A small stone with fine bubbles; a wooden diffuser option with finer mist.
- [ ] **0948 [P3 S] CO2 diffuser.** A small glass diffuser with a mist stream and a drop checker that changes colour.
- [ ] **0949 [P3 S] Thermometer.** A slim glass thermometer on the side pane with a readable level.
- [ ] **0950 [P3 S] Sponge filter.** A sponge filter option for shrimp tanks, with shrimp grazing on it.

### 10.6 Rooms

- [ ] **0951 [P1 S] Room value plan.** In every `ENVIRONMENT_PRESETS` entry, the room is darker and less saturated than the tank's brightest area. Measure with `frame_metrics.gd` and adjust `room_darkness`.
- [ ] **0952 [P2 S] `bedroom_desk`.** Warm lamp pool on the desk, cool ambient elsewhere.
- [ ] **0953 [P2 S] `sunny_window`.** A window light patch that moves across the wall over the day.
- [ ] **0954 [P2 S] `dark_cabinet`.** Near-black surround with a faint rim of light along the cabinet edge.
- [ ] **0955 [P2 S] `forest_window`.** Green dappled light on the wall.
- [ ] **0956 [P2 S] `blackwater_den`.** Amber lamp, dark wood, low ambient.
- [ ] **0957 [P2 S] `counter_mirror`.** A mirror behind the tank that shows a dim, blurred back view.
- [ ] **0958 [P3 S] `green_corner`.** House plants frame the tank with out-of-focus leaves in the foreground.
- [ ] **0959 [P3 S] New: `studio`.** A seamless grey backdrop with soft top light for clean photos.
- [ ] **0960 [P3 S] New: `shop_shelf`.** Rows of other softly lit tanks blurred in the background.

### 10.7 Window and weather

- [ ] **0961 [P1 S] Sky gradient by time.** `_build_sky_plane` colours follow `day_phase` with distinct dawn, noon, dusk and night ramps.
- [ ] **0962 [P2 S] Clouds drift.** Backdrop cloud layers move slowly at different speeds.
- [ ] **0963 [P2 S] Rain.** `_build_rain` streaks plus `_maybe_rain_on_glass` beads on the window, with dimmer cooler room light.
- [ ] **0964 [P2 S] City at night.** `_build_city_lights` windows turn on and off slowly.
- [ ] **0965 [P2 S] Stars and moon.** `_build_stars` twinkle; `_build_moon` shows phase (ties to 0762).
- [ ] **0966 [P2 S] Sun patch.** A warm rectangle of light crosses the floor and can touch the tank, raising caustics on that side.
- [ ] **0967 [P3 S] Snow.** A winter weather option with slow flakes.
- [ ] **0968 [P3 S] Fog.** A morning option with a pale flat sky and no shadows.
- [ ] **0969 [P3 S] Lightning.** In `storm`, rare distant flashes that respect the photosensitivity limit of 0799.
- [ ] **0970 [P3 S] Real-weather toggle.** Off by default: no network use; this item only adds a manual weather picker.

### 10.8 Props

- [ ] **0971 [P2 S] Mug steam.** `_build_room_mug`: a thin steam wisp in the morning.
- [ ] **0972 [P2 S] Clock.** `_build_room_clock` hands follow the tank clock (`clock_hand_rotations`).
- [ ] **0973 [P2 S] Record player.** `_build_room_record_player` spins when music plays.
- [ ] **0974 [P2 S] Lava lamp.** `_build_room_lava_lamp` blobs move slowly and tint the wall.
- [ ] **0975 [P2 S] Lamp.** `_build_room_lamp` has a warm cone and can be toggled by clicking it.
- [ ] **0976 [P2 S] Books.** `_build_room_books` spines use the palette's muted ramps; one has the game's name.
- [ ] **0977 [P3 S] House plant.** `_build_room_plant` leaves sway slightly near an open window.
- [ ] **0978 [P3 S] Fish food tin.** A small tin beside the tank that opens when feeding.
- [ ] **0979 [P3 S] Net and scissors.** Aquascaping tools hung on the stand.
- [ ] **0980 [P3 S] Seasonal prop.** One prop changes with the season (ties to ornaments `pumpkin`, `gift_box`, `blossom_tree`).

### 10.9 Tank and room share light

- [ ] **0981 [P1 S] Tank glow on the wall.** `_sync_tank_glow_globals` (`iaq_tank_glow`) casts a soft coloured glow on the wall behind and the surface below.
- [ ] **0982 [P2 S] Glow colour follows water.** The glow takes the water preset's colour.
- [ ] **0983 [P2 S] Ripple light on the ceiling.** A faint moving caustic above an open-top tank at night.
- [ ] **0984 [P2 S] Room lamp reaches the tank.** `iaq_room_light` adds a warm side fill on the near pane.
- [ ] **0985 [P2 S] Window light reaches the tank.** Morning sun from the window adds a directional warm tint from that side.
- [ ] **0986 [P3 S] Room haze.** `room_haze_strength` gives the room slight depth haze.
- [ ] **0987 [P3 S] Night contrast.** At night with the room dark, the tank is the only light.
- [ ] **0988 [P3 S] Daylight washout.** At noon by a sunny window, the tank's glow on the wall is nearly invisible.
- [ ] **0989 [P3 S] Glow flicker.** Tank glow flickers faintly with surface motion.
- [ ] **0990 [P3 S] Tick cost.** `tick_room_lights` stays under its current cost.

### 10.10 Backgrounds and QA

- [ ] **0991 [P1 S] Tank background options.** A back-panel setting: clear, black, frosted white, gradient blue, and a soft painted scene, built as a quad behind the back glass in `world.gd`.
- [ ] **0992 [P2 S] Frosted glow.** The frosted background lights evenly from behind (pairs with `iaq_backlight`).
- [ ] **0993 [P2 S] Gradient by time.** The gradient background follows day phase.
- [ ] **0994 [P2 S] Background in looks.** Each background reads correctly under watercolor (0381).
- [ ] **0995 [P2 S] Scenario defaults.** Iwagumi: frosted; blackwater: black; reef: blue.
- [ ] **0996 [P3 S] Player image.** Not in scope: note that custom image backgrounds are deferred.
- [ ] **0997 [P3 S] Environment thumbnails.** Each environment preset has a thumbnail in the picker.
- [ ] **0998 [P3 S] Smoke.** All environments and backgrounds build on all tank shapes (`smoke_tank_shapes.gd` pattern).
- [ ] **0999 [P3 S] Cost.** Room build time printed and unchanged.
- [ ] **1000 [P3 S] Review sheet.** Every environment at day and night under `output/`.
