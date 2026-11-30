# BEAUTY 2000 · Volume 07 — invertebrates, corals, eggs, and plant craft (1201–1400)

Rules, format and guards: [README.md](README.md). Motion is owned by `CREATURE_MOTION_700` and plant growth behaviour by `PLANT_NATURALISM_1000_IDEAS`; these items are about how things look. Grep first; tick as already shipped if present.

## 13 · Shrimp, snails, corals, eggs (1201–1300)

**Verify:** `dev/fauna_portrait.tscn` (Life Library renderer) through `scripts/dev_run.sh`, and `dev/invert_motion_probe.tscn` if a body build changes.

### 13.1 Shrimp bodies

- [ ] **1201 [P1 S] Translucent shell.** `shrimp.gd` `_build_caridean_core`: body voxels use the translucent material path at 70% so gut line and background show through.
- [ ] **1202 [P1 S] Gut line.** A dark thin line along the back that turns the colour of the last food eaten.
- [ ] **1203 [P2 S] Segment bands.** Each abdominal segment has a slightly darker rear edge.
- [ ] **1204 [P2 S] Eyes on stalks.** `_build_eyes`: black dot with a 1-px highlight, set wide.
- [ ] **1205 [P2 S] Antennae.** `_build_antenna_chain` antennae are pale, thin, and catch light at the tips.
- [ ] **1206 [P2 S] Legs.** `_build_legs` are paler than the body and nearly clear at the tips.
- [ ] **1207 [P2 S] Tail fan.** The tail fan spreads with a contrasting edge colour.
- [ ] **1208 [P3 S] Saddle and eggs.** Berried females show yellow or green eggs under the abdomen (`_spawn_egg_cluster`).
- [ ] **1209 [P3 S] Moult.** `_spawn_exuvia` leaves a ghost-white empty shell that others eat.
- [ ] **1210 [P3 S] Fresh moult colour.** A newly moulted shrimp is paler for a few minutes.

### 13.2 Shrimp kinds and colours

- [ ] **1211 [P1 S] Colour grades.** `_build_shrimp_pattern`: red grades from patchy translucent to solid opaque, as selectable shell coverage.
- [ ] **1212 [P2 S] Blue.** A deep blue form with darker blue patches.
- [ ] **1213 [P2 S] Yellow.** Yellow form with a pale dorsal racing stripe.
- [ ] **1214 [P2 S] Banded red-white.** Hard-edged red and white bands.
- [ ] **1215 [P2 S] Clear algae-eater.** Nearly clear with rows of small dots and dashes along the flank.
- [ ] **1216 [P2 S] Fan shrimp.** `_build_filter_fans` fans open as pale feathery hands facing the current.
- [ ] **1217 [P2 S] Crab.** `_build_crab_core`: carapace with a lighter rim, claws with coloured tips.
- [ ] **1218 [P2 S] Lobster/crayfish.** `_build_lobster_core`: large claws with a contrasting underside, tail segments banded.
- [ ] **1219 [P3 S] Mantis.** `_build_mantis_core`: multi-coloured body (green, orange, blue) and prominent eyes.
- [ ] **1220 [P3 S] Marine cleaner.** `_spawn_marine_shrimp`: red back with a white stripe and long white antennae.

### 13.3 Snails

- [ ] **1221 [P1 S] Shell spiral reads.** `snail_shell.gd`: each whorl (`whorl_count`) is separated by a darker suture line.
- [ ] **1222 [P1 S] Shell highlight.** One highlight voxel on the upper curve of the largest whorl.
- [ ] **1223 [P2 S] Patterns.** `shell_pattern` values produce stripes, zigzags, spots and bands that follow the spiral.
- [ ] **1224 [P2 S] Body.** Foot is paler than the shell with fine speckles; darker for dark-shelled forms.
- [ ] **1225 [P2 S] Eye stalks.** `_tick_eye_stalks` stalks have dark tips.
- [ ] **1226 [P2 S] Operculum.** `_tick_operculum` door visible as a darker disc when retracted.
- [ ] **1227 [P2 S] Shell wear.** `_apply_shell_visual`: low carbonate shows as pale pitting at the apex.
- [ ] **1228 [P3 S] Algae on shells.** Old snails carry a faint green patch on the shell.
- [ ] **1229 [P3 S] Growth line.** New shell at the lip is paler and thinner.
- [ ] **1230 [P3 S] Slime trail.** Covered by 0877; confirm it shows on glass too.

### 13.4 Snail kinds

- [ ] **1231 [P2 S] Round striped.** A `shell_shape` preset with a low round shell and black-gold stripes.
- [ ] **1232 [P2 S] Round zigzag.** Same shape with dark zigzag on olive.
- [ ] **1233 [P2 S] Horned.** Small yellow-and-black shell with two or three horn voxels.
- [ ] **1234 [P2 S] Apple shape.** Large globular shell in gold, ivory, blue and purple forms, with long tentacles.
- [ ] **1235 [P2 S] Flat coil.** A flat spiral in red, pink and blue, body red.
- [ ] **1236 [P2 S] Cone.** `trumpet_snail.gd`: long cone with brown flame marks.
- [ ] **1237 [P3 S] Striped cone.** Yellow and dark brown bands on a cone (a snail-eater).
- [ ] **1238 [P3 S] Long snout.** Long dark cone with a bright orange or yellow speckled body.
- [ ] **1239 [P3 S] Tiny bladder.** Small translucent shell with gold flecks.
- [ ] **1240 [P3 S] Marine turbo.** The default `turbo` shape in pale grey with a pearl lip.

### 13.5 Clams, cucumbers, worms

- [ ] **1241 [P2 S] Clam mantle.** `clam.gd` `_build_body`: mantle in electric blue, green or gold with a spotted pattern; shell pale and ridged.
- [ ] **1242 [P2 S] Clam opens to light.** Mantle spreads wider under the fixture and withdraws in shadow.
- [ ] **1243 [P2 S] Freshwater mussel.** A dark oval shell half-buried with a pale siphon edge.
- [ ] **1244 [P2 S] Sea cucumber.** `sea_cucumber.gd`: soft body with rows of pale bumps and a feathery mouth.
- [ ] **1245 [P2 S] Bristle worm.** `bristle_worm.gd`: pink segments with white bristle tufts.
- [ ] **1246 [P3 S] Wriggle worm.** `wriggle_worm.gd`: thin red-brown, paler at the tips.
- [ ] **1247 [P3 S] Feather duster.** A fan of banded feathers on a tube that snaps shut (if present; else skip).
- [ ] **1248 [P3 S] Planaria.** Tiny flat pale shape on the glass with two eye dots (pest indicator).
- [ ] **1249 [P3 S] Limpets.** Tiny domes on glass and stone.
- [ ] **1250 [P3 S] Scuds.** Curved specks that dart among mosses.

### 13.6 Coral forms

- [ ] **1251 [P1 S] Branching.** `_grow_branching` / `_grow_staghorn_fern`: tips paler than the base, with a growth-tip colour.
- [ ] **1252 [P1 S] Plate.** `_grow_plate`: concentric growth rings and a pale rim.
- [ ] **1253 [P2 S] Brain.** `_grow_brain`: ridges in one colour, valleys in a contrasting colour.
- [ ] **1254 [P2 S] Feathery.** `_grow_feathery`: soft fronds lighter toward the tips.
- [ ] **1255 [P2 S] Dome.** `_grow_dome`: polyp dots in a regular pattern on a darker base.
- [ ] **1256 [P2 S] Sponge.** `_grow_sponge`: matte with dark pore dots.
- [ ] **1257 [P2 S] Anemone.** `_grow_anemone`: tentacles with coloured tips and a paler column.
- [ ] **1258 [P3 S] Architecture accent.** `_add_architecture_accent` uses a consistent second colour per colony.
- [ ] **1259 [P3 S] Encrusting base.** The colony base spreads slightly onto the rock in a pale film.
- [ ] **1260 [P3 S] Coral shadow.** Plates and branches cast soft shade on what is below.

### 13.7 Polyps and colour

- [ ] **1261 [P1 S] Polyp tips.** `_register_polyp_tip` / `_animate_polyp_tips`: tips are a brighter second colour.
- [ ] **1262 [P2 S] Day and night.** Polyps extend by day or by night depending on form; colour shifts with extension.
- [ ] **1263 [P2 S] Colour morphs.** Each form has three or four colour morphs (green, purple, pink, gold).
- [ ] **1264 [P2 S] Two-tone colonies.** Base and tips in complementary colours.
- [ ] **1265 [P2 S] Feeding response.** Polyps flush when food particles drift past.
- [ ] **1266 [P3 S] Growth margin.** New growth at edges is pale.
- [ ] **1267 [P3 S] Variation.** Colonies of one morph differ slightly in hue.
- [ ] **1268 [P3 S] Shaded sides.** The underside of a colony is darker and cooler.
- [ ] **1269 [P3 S] Clownfish host.** A reef fish nestling in an anemone tints slightly with the tentacle colour.
- [ ] **1270 [P3 S] Coral sheet.** All forms × morphs in one capture.

### 13.8 Eggs and fry

- [ ] **1271 [P1 S] Egg anatomy.** `egg.gd` `_build_visual`: clear shell, yolk dot; eyes appear as two dark specks at 60% `development_fraction`.
- [ ] **1272 [P2 S] Egg colour by species.** Amber, white, green or clear by family.
- [ ] **1273 [P2 S] Fungus.** Dead eggs turn opaque white and fuzzy.
- [ ] **1274 [P2 S] Clutches.** Clutches sit in neat rows on leaves or stone for cichlids, scattered for tetras.
- [ ] **1275 [P2 S] Bubble nests.** `spawn_nest_bubble`: a raft of small bubbles at the surface with eggs as dots inside.
- [ ] **1276 [P2 S] Hatch.** A tiny pop and a clear wriggler with a yolk sac.
- [ ] **1277 [P3 S] Snail eggs.** `snail_egg.gd` jelly clutch with visible dots; pink clutch above water for apple-shape snails.
- [ ] **1278 [P3 S] Shrimp eggs.** Colour changes from yellow-green to grey as they develop.
- [ ] **1279 [P3 S] Fry growth.** Fry gain pigment in stages: eye, gut, spine line, then body colour.
- [ ] **1280 [P3 S] Guarding parents.** Parents near eggs show breeding colours (ties to 1187).

### 13.9 Fluorescence and bleaching

- [ ] **1281 [P1 M] Coral fluorescence.** Under blue-heavy light (`light_spectrum` or the `deep_blue` preset), coral voxels with a `fluoro_color` emit that colour: add an emissive term to the coral material scaled by the blue share of the light.
- [ ] **1282 [P2 S] Fluoro colours.** Green, orange, red and cyan fluorescence assigned per morph.
- [ ] **1283 [P2 S] Glow feeds bloom.** Fluorescing corals exceed the bloom threshold slightly at night.
- [ ] **1284 [P2 S] Fluorescent fish and inverts.** A few reef fish and the clam mantle pick up a weaker version.
- [ ] **1285 [P2 S] Bleaching.** `_apply_bleach_tint`: colour drains to white from the tips inward; `bleach_glow_dim` lowers fluorescence.
- [ ] **1286 [P2 S] Recovery.** Colour returns from the base outward.
- [ ] **1287 [P3 S] Dawn and dusk blues.** Reef tanks get a 10-minute blue-only period at each end of the day.
- [ ] **1288 [P3 S] Moonlight glow.** A faint glow under moonlight.
- [ ] **1289 [P3 S] Looks.** Under `lantern`, fluorescence is the main light source.
- [ ] **1290 [P3 S] Photosensitivity.** No pulsing; fluorescence changes only with the light.

### 13.10 Checks

- [ ] **1291 [P2 S] Invert portrait sheet.** One capture with shrimp kinds, snail kinds, clam, cucumber.
- [ ] **1292 [P2 S] Tank-scale check.** Each invert identifiable at the default camera.
- [ ] **1293 [P2 S] Watercolor check.** Re-run 0391–0400.
- [ ] **1294 [P2 S] Pixel check.** Shrimp eyes and snail spirals survive quantize at 512×288.
- [ ] **1295 [P2 S] Batching unaffected.** If inverts move onto `VoxelBatch` (see the modeling plan), colours still apply per instance.
- [ ] **1296 [P3 S] Library text.** Descriptions mention the visible traits.
- [ ] **1297 [P3 S] Smoke.** Every shrimp body plan and snail shape builds.
- [ ] **1298 [P3 S] Cost.** `dev/fauna_sync_cost_probe.gd` unchanged.
- [ ] **1299 [P3 S] Colour-blind.** Red and blue shrimp separate under each remap.
- [ ] **1300 [P3 S] Review sheet.** `shrimp_sanctuary`, `snail_bar`, `reef`, `polyp_lab` captures.

## 14 · Plant craft: leaves, colour, health, growth (1301–1400)

**Verify:** `dev/plant_inspect.tscn` (back up tanks first, or run through `scripts/dev_run.sh`), then a `valli_jungle` capture.

### 14.1 Leaf shading

- [ ] **1301 [P1 S] Light side and shade side.** `foliage.gdshader` with `foliage_light_dir`: leaves facing the light are lighter and yellower; leaves facing away are darker and bluer.
- [ ] **1302 [P1 S] Translucency.** `sss_strength` / `sss_color`: thin leaves between camera and light glow yellow-green.
- [ ] **1303 [P2 S] Daylight response.** `sss_daylight` raises translucency at noon and lowers it at dusk.
- [ ] **1304 [P2 S] Wet sheen.** `wet_sheen_strength`: a thin highlight along the upper edge of broad leaves.
- [ ] **1305 [P2 S] Golden hour.** `golden_hour` warms the lit side only.
- [ ] **1306 [P2 S] Depth shading.** Leaves lower in the plant are darker (self-shade), via `_apply_baked_self_occlusion`.
- [ ] **1307 [P2 S] Underside.** `tone_under` leaves show a paler or red underside when they turn in the current.
- [ ] **1308 [P3 S] Caustic patches.** `aquatic_caustic_intensity` on broad leaves only (ties to 0712).
- [ ] **1309 [P3 S] Fixture glow.** `tank_fixture_glow` lights the canopy top more than the base.
- [ ] **1310 [P3 S] Vibrancy.** `color_vibrancy` per plant scales with health.

### 14.2 Leaf colour

- [ ] **1311 [P1 S] Ramps with hue travel.** `plant.gd` `PLANT_RAMP`: each ramp runs from blue-green shadow to yellow-green light, not one hue at different values.
- [ ] **1312 [P1 S] New growth colour.** Young leaves are lighter and often pink or bronze for red species.
- [ ] **1313 [P2 S] Micro variation.** `_micro_vary_color` gives each leaf ±3% hue and value.
- [ ] **1314 [P2 S] Midrib.** A paler centre line on broad leaves.
- [ ] **1315 [P2 S] Leaf edge.** A darker edge voxel on thick leaves (anubias); a paler edge on thin ones.
- [ ] **1316 [P2 S] Red under strong light.** Stems that redden with light show a gradient from green base to red tip.
- [ ] **1317 [P2 S] Petiole.** Leaf stalks are paler and browner than blades.
- [ ] **1318 [P3 S] Stem colour.** Stems are distinct from leaves: green, red-brown or pale.
- [ ] **1319 [P3 S] Night colour.** Stem plants fold slightly and darken at night.
- [ ] **1320 [P3 S] Palette check.** `dev/regenerate_planted_palette.gd` covers every ramp entry.

### 14.3 Leaf shapes

- [ ] **1321 [P1 S] Shape sheet.** Capture every `LeafShapes` template (paddle, ribbon, lance, needle, oval, round, lobed, spade, cordate, pinnate, starburst, four_leaf, fingered, downy) in one image; each must be nameable.
- [ ] **1322 [P2 S] Tips.** Lance and spade leaves end in a single-voxel tip.
- [ ] **1323 [P2 S] Bases.** Cordate leaves have a visible notch at the stalk.
- [ ] **1324 [P2 S] Ribbon twist.** `build_ribbon` ribbons show a half twist along their length for vallisneria.
- [ ] **1325 [P2 S] Pinnate spacing.** Leaflets alternate and shorten toward the tip.
- [ ] **1326 [P2 S] Needle whorls.** Needles radiate evenly and vary slightly in length.
- [ ] **1327 [P3 S] Fingered lobes.** Lobe count varies by leaf age.
- [ ] **1328 [P3 S] Downy.** `build_downy` fine leaves read as a soft cloud at distance.
- [ ] **1329 [P3 S] Template cache.** `template_cache_stats` after changes; no cache growth.
- [ ] **1330 [P3 S] `VOXEL_SIZE`.** Check 0.32 against the smallest leaves; adjust per-template detail only.

### 14.4 Leaf modifiers

- [ ] **1331 [P2 S] Variegation.** Irregular pale margins or centres, different on every leaf.
- [ ] **1332 [P2 S] Quilted.** `_quilt_offset` hammered texture shows as alternating light and dark voxels with a highlight on raised cells.
- [ ] **1333 [P2 S] Wavy edge.** `_wave_x_offset` ruffles are regular along the edge and catch light on crests.
- [ ] **1334 [P2 S] Iridescence.** `iridescent_shift` shows a blue sheen at grazing angles on buce and ferns.
- [ ] **1335 [P2 S] Glitter spots.** Pale speckles ("stardust") on dark leaves, random per leaf.
- [ ] **1336 [P3 S] Veins.** Side veins as slightly darker lines on the largest leaves.
- [ ] **1337 [P3 S] Hairs.** Fine pale edge on fuzzy species.
- [ ] **1338 [P3 S] Holes.** Fenestrated leaves for lace-type plants.
- [ ] **1339 [P3 S] Curl.** Leaf edges curl up or down by species.
- [ ] **1340 [P3 S] Modifier sheet.** One capture showing each modifier on a paddle leaf.

### 14.5 Growth and age

- [ ] **1341 [P1 S] Unfurl.** `_animate_leaf_unfurl`: a new leaf starts rolled and pale, opens over its growth time.
- [ ] **1342 [P2 S] Youth scale.** `_visual_youth_scale`: young plants are a fresher green overall.
- [ ] **1343 [P2 S] Old leaves.** Oldest leaves at the base are darker with a few algae specks.
- [ ] **1344 [P2 S] Senescence.** `_enter_senescence` and `foliage_senescent_mm.gdshader`: yellowing from the tip, then translucent brown, then gone.
- [ ] **1345 [P2 S] Trim scars.** A cut stem shows a pale cut face that heals.
- [ ] **1346 [P2 S] Side shoots.** `_grow_side_shoot_at`: new shoots are lighter than the parent.
- [ ] **1347 [P3 S] Internode stretch.** `_current_etiolation`: leggy growth under low light is paler.
- [ ] **1348 [P3 S] Growth sparkle.** Covered by 0882.
- [ ] **1349 [P3 S] Height marker.** `_update_height_ghost_marker` is subtle and themed.
- [ ] **1350 [P3 S] Time-lapse check.** A timelapse of one stem over five in-game days.

### 14.6 Health you can read

- [ ] **1351 [P1 S] Deficiency colours.** `stress_color` / `STRESS_RAMP`: nitrogen (old leaves yellow), iron (new leaves pale), potassium (pinholes), each distinct.
- [ ] **1352 [P2 S] Melting.** Transition melt shows translucent patches spreading from the leaf edge.
- [ ] **1353 [P2 S] Algae on leaves.** Slow-growing leaves gather green spot or black tufts at the edges.
- [ ] **1354 [P2 S] Burn.** Too much light bleaches upper leaves.
- [ ] **1355 [P2 S] Recovery flush.** After a fix, new growth is visibly healthy above the damaged leaves.
- [ ] **1356 [P2 S] Mood.** `_tick_plant_mood` maps to a small overall vibrancy shift.
- [ ] **1357 [P3 S] Nibble marks.** Grazed leaves have notches.
- [ ] **1358 [P3 S] Root tabs.** A faint darker green halo of healthy growth around a root tab.
- [ ] **1359 [P3 S] CO2 response.** Plants with good CO2 pearl and stand more upright.
- [ ] **1360 [P3 S] Health legend.** The plant inspector shows a small colour key.

### 14.7 Stems, roots, runners

- [ ] **1361 [P1 S] Roots at the glass.** `build_roots` / `_add_root`: white root tips visible against the front glass in the substrate (ties to `root_density`).
- [ ] **1362 [P2 S] Aerial roots.** Stems send thin white roots from nodes.
- [ ] **1363 [P2 S] Rhizomes.** `_extend_rhizome`: thick green-brown rhizome visible on wood and stone with pale root hairs.
- [ ] **1364 [P2 S] Holdfasts.** `_build_holdfast_anchor`: roots grip the hardscape surface.
- [ ] **1365 [P2 S] Runners.** `build_runner`: a pale runner with a small plantlet at the end.
- [ ] **1366 [P2 S] Root colour by substrate.** Roots stain slightly in dark soil.
- [ ] **1367 [P3 S] Floating roots.** `_root_curtain` on floaters: fine, pale, with darker tips.
- [ ] **1368 [P3 S] Bulbs.** A visible bulb at the base of bulb plants.
- [ ] **1369 [P3 S] Stem nodes.** Slightly thicker, darker nodes at each leaf pair.
- [ ] **1370 [P3 S] Root growth direction.** `_nutrient_seeking_root_angle` leads to visible root clustering near tabs.

### 14.8 Flowers and seeds

- [ ] **1371 [P1 S] Flower colour.** `build_flower` / `make_flower_foliage`: petals in a clean saturated colour with a contrasting centre.
- [ ] **1372 [P2 S] Spikes.** `build_spike_bud` / `build_spike_flower`: small flowers open from the bottom of the spike upward.
- [ ] **1373 [P2 S] Crypt flowers.** `build_crypt_flower`: a twisted trumpet in maroon and cream.
- [ ] **1374 [P2 S] Anubias flower.** A cream spathe and spadix.
- [ ] **1375 [P2 S] Surface flowers.** Flowers held at or above the surface with a reflection ring.
- [ ] **1376 [P2 S] Buds.** `build_bud` buds swell and show colour before opening.
- [ ] **1377 [P3 S] Seed pods.** `build_seed_pod` ripen from green to brown and split.
- [ ] **1378 [P3 S] Floater flowers.** `_tick_flowering` / `_add_flower_voxel` for water hyacinth (lilac spike) and frogbit (small white).
- [ ] **1379 [P3 S] Petal fall.** Covered by 0885.
- [ ] **1380 [P3 S] Flower lean.** `_stabilize_flower_against_lean` keeps flowers upright.

### 14.9 Canopy

- [ ] **1381 [P1 S] Surface break.** `_spawn_meniscus_break`: a small dimple and ring where a leaf touches the surface.
- [ ] **1382 [P2 S] Layover.** `_apply_canopy_layover`: long leaves bend and trail along the surface with the flow.
- [ ] **1383 [P2 S] Emersed leaves.** Leaves above water are thicker, darker and glossier.
- [ ] **1384 [P2 S] Canopy shade.** The shade under a canopy is soft-edged and green-tinted.
- [ ] **1385 [P2 S] Depth layers.** Foreground, midground and background plants differ in value: lightest at the front or back by lighting preset.
- [ ] **1386 [P2 S] LOD.** `PLANT_LOD_BASE_RANGE` transitions are invisible at the default camera.
- [ ] **1387 [P3 S] Bob.** `_stop_canopy_bob` settles without a snap.
- [ ] **1388 [P3 S] Gust.** `apply_gust_tilt` when a big fish passes.
- [ ] **1389 [P3 S] Light through canopy.** Dappled light on the bed under leaves.
- [ ] **1390 [P3 S] Jungle check.** `valli_jungle` and `hex_jungle` captures.

### 14.10 Tools

- [ ] **1391 [P2 S] Isolated plant inspect.** `dev/plant_inspect.gd` sets `capture_mode` like `visual_capture.gd` so it stops touching real saves.
- [ ] **1392 [P2 S] Species lineup.** A harness that plants one of each `real_species_library.gd` `entries()` item in a row for a single capture.
- [ ] **1393 [P2 S] Look support.** `look=` works in `plant_inspect`.
- [ ] **1394 [P2 S] Health strip.** One species at five health levels in one capture.
- [ ] **1395 [P2 S] Age strip.** One species at five ages.
- [ ] **1396 [P3 S] Smoke.** Every leaf template and modifier builds.
- [ ] **1397 [P3 S] Cost.** Leaf bake queue (`_process_leaf_bake_queue`) time unchanged.
- [ ] **1398 [P3 S] Pixel check.** Thin leaves do not flicker at 512×288.
- [ ] **1399 [P3 S] Watercolor check.** Re-run 0331–0340.
- [ ] **1400 [P3 S] Doc.** Add the harness commands to `AGENTS.md`.
