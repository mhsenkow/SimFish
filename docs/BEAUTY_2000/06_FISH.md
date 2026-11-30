# BEAUTY 2000 · Volume 06 — fish (1001–1200)

Rules, format and guards: [README.md](README.md).

Nothing here adds a moving voxel or a pivot. Colour, pattern and shader changes are free; shape changes stay inside `_build_body`'s existing voxel counts. Motion is owned by `CREATURE_MOTION_700`; do not duplicate it.

**Verify (both sections):**

```bash
FISH_PORTRAIT_SPECIES=guppy,betta VISUAL_CAPTURE_CAM="0.0,-0.02,4.5,0.62" \
  scripts/dev_run.sh --path shaders-godot/godot-project res://dev/fish_portrait.tscn
```

Judge at tank scale too (15–30 px long), not only in the portrait.

## 11 · Fish look (1001–1100)

### 11.1 Form and shading

- [x] **1001 [P1 S] Countershading on every fish.** In `_build_body`, darken dorsal-row voxels 8–12% and lighten ventral-row voxels 8–12% in base colour before pattern paint, for any species without `pattern_type` 13.
- [x] **1002 [P1 S] Hue-shifted shading.** `AestheticsRuntime.fauna_shadow_color` lowers value; also rotate hue 8–12° toward blue. `fauna_highlight_color` rotates 6° toward yellow.
- [x] **1003 [P2 S] Flank highlight band.** One row of voxels at 60% body height gets a small value lift so the flank reads as rounded.
- [x] **1004 [P2 S] Belly colour.** Bellies take a paler, warmer version of the base colour, not white, unless the species is silver.
- [x] **1005 [P2 S] Head mass.** Head voxels are 5% darker on top and carry `head_color` cleanly to the gill line.
- [x] **1006 [P2 S] Gill line.** A one-voxel darker arc behind the head on fish longer than 8 voxels.
- [x] **1007 [P2 S] Peduncle taper colour.** The tail base darkens slightly so the caudal fin separates from the body.
- [ ] **1008 [P3 S] Body shapes read apart.** Lineup `fusiform`, `compressed`, `globiform`, `anguilliform`, `depressed` in a portrait; each silhouette must be nameable at 20 px.
- [x] **1009 [P3 S] Nuchal hump.** `nuchal_hump` fish get a highlight on the hump crest.
- [x] **1010 [P3 S] Armour plates.** `armor_plates` fish get alternating value on plate rows.

### 11.2 Scales and sheen

- [x] **1011 [P1 S] Scale rows.** `_paint_scale_rows`: every other row offset by half a voxel in value pattern so scales suggest a net, at ±3% value.
- [x] **1012 [P1 S] Metallic catch moves.** `metallic_strength` highlight slides along the flank with camera yaw and body bank, so a turning fish flashes.
- [x] **1013 [P2 S] Iridescent band.** `irid_strength` (INSTANCE_CUSTOM .a) forms one clear band along the lateral line for tetras and rasboras.
- [x] **1014 [P2 S] Iridescence hue by angle.** The band shifts between two species colours with view angle (e.g. neon blue to green).
- [x] **1015 [P2 S] Silver fish reflect the tank.** `metallic_scales` fish tint toward `iaq_water_body` on the flank and toward the light colour on the back.
- [x] **1016 [P2 S] Matte species.** Catfish and loaches have `metallic_strength` 0 and a soft velvet look (lower contrast).
- [x] **1017 [P3 S] Wet sheen on top.** A faint specular line along the dorsal ridge under top light.
- [x] **1018 [P3 S] Sheen at night.** Under moonlight, metallic fish show a cool edge only.
- [ ] **1019 [P3 S] Scale loss when sick.** Low health dulls `metallic_strength` and `irid_strength` to 30%.
- [ ] **1020 [P3 S] Probe.** `dev/fish_flash_probe.tscn` after changes to sheen.

### 11.3 Pattern painting

- [ ] **1021 [P1 S] Pattern edges.** `_paint_lateral_pattern`: a one-voxel mid-tone between pattern and base where `bar_edged` is off, so patterns are not stair-stepped blocks.
- [ ] **1022 [P1 S] Pattern follows the body curve.** Lateral stripes (type 1, 10) bend slightly down toward the tail following the spine.
- [ ] **1023 [P2 S] Bars taper.** Vertical bars (type 3) are widest at the dorsal edge and narrow toward the belly.
- [ ] **1024 [P2 S] Spots vary.** Spots (type 2) use `_pattern_hash` for size variation and avoid the eye and gill line.
- [ ] **1025 [P2 S] Reticulation scale.** Type 6 scales its cell size to body length through `pattern_scale`.
- [ ] **1026 [P2 S] Ocelli.** Type 9 and `eye_spot` have a dark centre, a light ring and a mid-tone outer ring.
- [ ] **1027 [P2 S] Two patterns.** `pattern_type_b` with `pattern_blend`: the second pattern occupies the rear half or the fins, not a uniform overlay.
- [ ] **1028 [P2 S] Fins carry pattern.** `caudal_stripes` and `color_dot_count` extend onto tail and dorsal voxels.
- [ ] **1029 [P3 S] Constellation.** Type 14 dots get a slight emissive lift at night.
- [ ] **1030 [P3 S] Pattern sheet.** Capture all 15 `pattern_type` values on one body shape for review.

### 11.4 Fins

- [ ] **1031 [P1 S] Fin gradient.** Fins fade from body colour at the base to `tail_color` / `accent_color` at the tip over the fin's length.
- [ ] **1032 [P1 S] Translucent tips.** `fin_translucency` rises toward the fin edge so tips show the water behind.
- [ ] **1033 [P2 S] Fin edge line.** The outermost fin voxels take a darker or lighter trim colour per species.
- [ ] **1034 [P2 S] Tail shapes read apart.** The six `tail_shape` values are distinguishable at 20 px; adjust `_add_tail_fin_voxel` placement within the existing count.
- [ ] **1035 [P2 S] Fork depth.** `tail_fork_depth` visibly changes the notch.
- [ ] **1036 [P2 S] Dorsal profile.** `dorsal_height_factor` and `dorsal_length_factor`: sail, spike and low ridge profiles are distinct.
- [ ] **1037 [P2 S] Second dorsal and adipose.** `second_dorsal` and `adipose_fin` appear as a separate small fin, coloured as an accent.
- [ ] **1038 [P3 S] Ventral feelers.** `ventral_feelers` (gouramis) are a thin pale line.
- [ ] **1039 [P3 S] Pectorals.** Pectoral fins are nearly clear with one bright leading-edge voxel.
- [ ] **1040 [P3 S] Fin damage.** Nipped fins show a ragged edge (colour-only: darker tip voxels hidden), healing over time.

### 11.5 Eyes and faces

- [ ] **1041 [P1 S] Eye ring.** Around the dark eye core (`mat_eye`), a one-voxel ring in a species iris colour (gold, red, silver, blue) where body size allows.
- [ ] **1042 [P1 S] Catchlight.** The highlight pixel sits upper-front of the pupil and shifts with `_eye_look`.
- [ ] **1043 [P2 S] Eye size by species.** `eye_size_factor` extremes (0.6 and 1.6) both read well; clamp the highlight so large eyes do not become white beads.
- [ ] **1044 [P2 S] Mouth.** A one-voxel darker mouth line placed by `mouth_orientation` (up, forward, down).
- [ ] **1045 [P2 S] Barbels.** `barbel_count` barbels are thin and pale, visible against dark substrate.
- [ ] **1046 [P2 S] Cheek colour.** Species with cheek patches (ram, krib, firemouth) get a small `marking_color` patch below the eye.
- [ ] **1047 [P3 S] Eye stripe.** A dark bar through the eye for species that have one (angelfish, ram).
- [ ] **1048 [P3 S] Sleepy eyes.** Sleeping fish dim the catchlight.
- [ ] **1049 [P3 S] Alert eyes.** On startle, the catchlight brightens for a moment (`_music_eye_flash` pattern).
- [ ] **1050 [P3 S] Juvenile eyes.** Juveniles have proportionally larger eyes through `_maturity_scale`.

### 11.6 Colour by state

- [ ] **1051 [P1 S] Breeding colour.** `_tick_fauna_body_color`: fish in breeding condition raise saturation 15% and deepen accent colours.
- [ ] **1052 [P1 S] Stress paling.** Stressed fish lose saturation and patterns fade; recovery is gradual.
- [ ] **1053 [P2 S] Night colours.** Tetras and pencilfish pale at night and regain colour over the first minutes of light.
- [ ] **1054 [P2 S] Dominance.** Dominant males are brighter; subordinate males are duller within the same species.
- [ ] **1055 [P2 S] Juvenile to adult.** `_apply_maturity_color` moves from grey-silver juvenile to full adult colour along the growth curve.
- [ ] **1056 [P2 S] Old age.** Very old fish fade slightly and gain a darker dorsal line.
- [ ] **1057 [P2 S] Fed glow.** For a short time after eating, `_color_vibrancy` lifts slightly.
- [ ] **1058 [P3 S] Gravid spot.** `gravid_spot` darkens as a livebearer nears birth.
- [ ] **1059 [P3 S] Mouthbrooder bulge.** `_update_mouthbrood_bulge` pairs with a darker throat.
- [ ] **1060 [P3 S] Display flush.** During flare or courtship, fins flush with accent colour for the duration.

### 11.7 Individuals

- [ ] **1061 [P1 S] No two alike.** `_apply_mixed_morph_jitter`: each fish varies hue ±4°, value ±5% and pattern phase, seeded by its id.
- [ ] **1062 [P2 S] Pattern counts vary.** Bar count and spot count vary by one or two within a species.
- [ ] **1063 [P2 S] Asymmetry.** Left and right flanks differ slightly in spot placement.
- [ ] **1064 [P2 S] Birthmarks.** One fish in twenty has a small off-colour patch that the residents panel mentions.
- [ ] **1065 [P2 S] Morph palettes.** `FishPigment.compose` blends `morph_palette` entries smoothly in offspring.
- [ ] **1066 [P2 S] Sexual dimorphism.** `dimorphism` controls how much duller and shorter-finned females are; visible at tank scale for guppies and bettas.
- [ ] **1067 [P3 S] Named favourites.** A favourited fish gets a very subtle extra catchlight so the player can find it.
- [ ] **1068 [P3 S] Lineage tint.** Descendants of a named founder keep one colour trait of that founder.
- [ ] **1069 [P3 S] Rare morphs.** Albino, leucistic and melanistic at very low rates, each with correct eye colour.
- [ ] **1070 [P3 S] Variation sheet.** Twelve guppies in one portrait; all distinguishable.

### 11.8 Distance

- [ ] **1071 [P1 S] Small-scale identity.** At 12 px, each species keeps its two most important colours. Define `signature_colors` per species and make the LOD path preserve them.
- [ ] **1072 [P2 S] Far fish simplify.** Beyond a distance, patterns drop to base plus one accent.
- [ ] **1073 [P2 S] Far fish haze.** Far fish shift toward water colour (`aerial_haze`) but keep value contrast with the background.
- [ ] **1074 [P2 S] Outline help.** `creature_outline_strength` rises slightly with distance in the pixel look.
- [ ] **1075 [P2 S] Eye survives.** The eye pixel is kept at every LOD.
- [ ] **1076 [P3 S] Schools as a mass.** A distant school reads as a shimmering band with occasional flashes.
- [ ] **1077 [P3 S] Near detail.** In macro, extra detail (scale rows, fin rays) fades in.
- [ ] **1078 [P3 S] Behind plants.** Fish behind foliage lose saturation slightly so layers separate.
- [ ] **1079 [P3 S] Against substrate.** Bottom dwellers get a slightly lighter dorsal edge on dark soil and darker on white sand.
- [ ] **1080 [P3 S] LOD sheet.** One species at five distances in one capture.

### 11.9 Groups

- [ ] **1081 [P1 S] School flash.** `_apply_belly_flash_uniform` fires across a school with a 50–100 ms stagger when it turns, so a wave of light crosses the group.
- [ ] **1082 [P2 S] Shared colour.** Fish in a school converge slightly in brightness; a lone fish of a schooling species is duller.
- [ ] **1083 [P2 S] Mixed schools.** Similar species schooling together keep their own colours.
- [ ] **1084 [P2 S] Pair glow.** A bonded pair of cichlids brighten together.
- [ ] **1085 [P2 S] Fry colours.** Fry are near-transparent with a dark eye, gaining colour with growth.
- [ ] **1086 [P3 S] Feeding frenzy.** During feeding, the whole tank's fish saturation lifts 5%.
- [ ] **1087 [P3 S] Territory edges.** Territorial fish darken at the border of their territory.
- [ ] **1088 [P3 S] Cleaner interaction.** `_find_nearest_cleaner` moments: the client fish pales and holds still.
- [ ] **1089 [P3 S] Predator presence.** Prey species dull slightly when a predator is near.
- [ ] **1090 [P3 S] Group sheet.** A school of 30 in one capture for review.

### 11.10 Tools

- [ ] **1091 [P1 S] Full-roster portrait.** A script that runs `dev/fish_portrait.tscn` in batches of six over all 76 species and writes one PNG per batch.
- [ ] **1092 [P2 S] Portrait under each look.** `VISUAL_CAPTURE_LOOK` works with `fish_portrait`.
- [ ] **1093 [P2 S] Tank-scale strip.** The portrait harness adds a second row at the default camera distance.
- [ ] **1094 [P2 S] Colour identity metric.** Print the mean hue distance between every pair of species at tank scale; flag pairs under a threshold.
- [ ] **1095 [P2 S] Library preview.** `library_panel.gd` previews use the same lighting as the tank default.
- [ ] **1096 [P3 S] Before/after.** `tools/look_diff.py` on portraits to review changes.
- [ ] **1097 [P3 S] Smoke.** Every species builds a body without error and has non-black base colour.
- [ ] **1098 [P3 S] Motion budget.** After any `_build_body` edit, moving-voxel counts per species match `docs/MOTION_BUDGET.md` and `dev/fauna_sync_cost_probe.gd` is unchanged.
- [ ] **1099 [P3 S] Colour-blind check.** The identity metric of 1094 under each `colorblind_palette`.
- [ ] **1100 [P3 S] Doc.** Add the portrait commands to `AGENTS.md`.

## 12 · One signature pass per species (1101–1200)

Each item: open the species entry (`TankConfig.SPECIES_LIBRARY` for the 21 core fish, `species_shelf.gd` for the rest), render a portrait, and adjust genome colour and pattern fields so the named trait is unmistakable at tank scale. Use only existing genome keys (`base_color`, `accent_color`, `tail_color`, `marking_color`, `head_color`, `pattern_type`, `pattern_type_b`, `pattern_*`, `metallic_scales`, `eye_spot`, `caudal_stripes`, `color_dot_count`, `bar_edged`, fin factors).

### 12.1 Core species

- [ ] **1101 [P2 S] `glassdart`.** A clear body with a bright spine line and silver gut; almost invisible until it turns.
- [ ] **1102 [P2 S] `mudsifter`.** Sandy mottle that matches the bed, with one pale stripe from eye to tail.
- [ ] **1103 [P1 S] `betta`.** Deep saturated body, fins a shade lighter with a contrasting edge; iridescent scale sheen on the flank.
- [ ] **1104 [P2 S] `killifish`.** Flame-patterned tail: yellow and red bands on the caudal, blue-green flank dots.
- [ ] **1105 [P1 S] `guppy`.** Plain olive body, tail carrying all the colour with spots or a snakeskin net.
- [ ] **1106 [P2 S] `endler`.** Neon patches of orange, green and black in an irregular mosaic on a tiny body.
- [ ] **1107 [P1 S] `rummy_nose`.** Red head stopping at the gill, silver body, black-and-white striped tail.
- [ ] **1108 [P2 S] `ember_tetra`.** Uniform glowing orange, slightly translucent, eye with an orange rim.
- [ ] **1109 [P2 S] `pufferfish`.** Round body, pale belly, dark-ringed spots on the back, large eye.
- [ ] **1110 [P2 S] `danio`.** Blue and gold horizontal stripes running unbroken into the tail.
- [ ] **1111 [P1 S] `corydoras`.** Bronze-green sheen on armour plates, pale belly, barbels visible.
- [ ] **1112 [P1 S] `angelfish`.** Silver with three black vertical bars, one through the eye; tall fins with trailing tips.
- [ ] **1113 [P2 S] `harlequin_rasbora`.** Copper-pink body with a black wedge on the rear flank (`pattern_type` 5).
- [ ] **1114 [P2 S] `otocinclus`.** Olive back, white belly, one dark lateral stripe ending in a tail spot.
- [ ] **1115 [P2 S] `bristlenose_pleco`.** Dark brown with pale dots, flat head, visible bristles as pale voxels.
- [ ] **1116 [P2 S] `dwarf_gourami`.** Alternating diagonal red and electric-blue bars, blue throat.
- [ ] **1117 [P2 S] `reef_fish`.** Check each `FishMorphs.REEF` entry has two saturated colours with a hard boundary.
- [ ] **1118 [P2 S] `hillstream_loach`.** Flattened body with a gold-on-black net pattern, spotted fins spread like a ray.
- [ ] **1119 [P2 S] `freshwater_gar`.** Long olive body, spotted tail half, pale belly, long snout with a dark stripe.
- [ ] **1120 [P2 S] `goby`.** Big head, two dorsal fins, banded body, eyes high on the head.
- [ ] **1121 [P2 S] `severum`.** Gold-green body with faint vertical bars and red-orange worm marks on the face.

### 12.2 Livebearers

- [ ] **1122 [P2 S] `black_balloon_molly`.** Velvet black, no sheen, round belly; eye barely visible, so add a thin gold iris.
- [ ] **1123 [P2 S] `gold_balloon_molly`.** Warm gold with paler fins and a darker dorsal edge.
- [ ] **1124 [P2 S] `sailfin_molly`.** Tall dorsal with rows of dots and an orange edge.
- [ ] **1125 [P2 S] `marble_molly`.** Black and white blotches (`pattern_type` 7) with no two alike.
- [ ] **1126 [P2 S] `platy`.** Red-orange body, black tail base marking.
- [ ] **1127 [P2 S] `sunset_platy`.** Yellow front grading to red rear across the body.
- [ ] **1128 [P2 S] `swordtail`.** Green lateral line, red body, sword edged in black on the lower tail.
- [ ] **1129 [P2 S] `black_swordtail`.** Black flank with green sheen, yellow sword.
- [ ] **1130 [P3 S] `mosquito_fish`.** Plain grey-olive with a net of scale edges and a dark eye bar; deliberately modest.

### 12.3 Cichlids

- [ ] **1131 [P1 S] `ram`.** Gold body, blue spangles, black bar through the eye, black dorsal front rays, red belly.
- [ ] **1132 [P2 S] `apisto`.** Dark lateral stripe, yellow face, extended red-edged dorsal and tail.
- [ ] **1133 [P2 S] `krib`.** Dark stripe, yellow cheek, cherry-red belly patch, ocelli in dorsal and tail.
- [ ] **1134 [P2 S] `convict`.** Clean black bars on grey-white; females with orange belly scales.
- [ ] **1135 [P2 S] `firemouth`.** Grey-blue body with a red throat and belly, black spot on the gill cover.
- [ ] **1136 [P2 S] `jewel`.** Red body covered in rows of turquoise spangles.
- [ ] **1137 [P1 S] `oscar`.** Dark olive-black with irregular orange marbling and an orange-ringed ocellus at the tail base.
- [ ] **1138 [P1 S] `discus`.** Round disc, nine faint vertical bars, turquoise wavy lines on a brown-red base, red eye.
- [ ] **1139 [P2 S] `frontosa`.** White-blue body with six broad black bars and a blue-tinted nuchal hump.
- [ ] **1140 [P2 S] `yellow_lab`.** Pure yellow with a black dorsal stripe and black fin edges.
- [ ] **1141 [P2 S] `demasoni`.** Alternating dark and light blue vertical bars, very crisp.
- [ ] **1142 [P2 S] `acei`.** Blue-violet body with yellow tail and fins.
- [ ] **1143 [P2 S] `peacock`.** Metallic blue head, yellow-orange shoulder, barred flank, spotted fins.

### 12.4 Tetras and rasboras

- [ ] **1144 [P1 S] `neon_tetra`.** Iridescent blue stripe from nose to adipose, red rear half below it, clear fins. The stripe uses `irid_strength`.
- [ ] **1145 [P2 S] `black_neon`.** Black stripe below a thin white-green stripe, red top of the eye.
- [ ] **1146 [P2 S] `lemon_tetra`.** Translucent yellow, black and yellow front edge on the anal and dorsal fins, red eye.
- [ ] **1147 [P2 S] `glowlight`.** Clear body with one glowing orange-red line that brightens at night.
- [ ] **1148 [P2 S] `penguin_tetra`.** Black stripe along the body that bends down into the lower tail lobe.
- [ ] **1149 [P2 S] `congo_tetra`.** Large iridescent scales shifting blue to gold, feathery grey-white tail extensions.
- [ ] **1150 [P2 S] `chili_rasbora`.** Tiny, red with a dark lateral stripe and red-edged fins.
- [ ] **1151 [P2 S] `galaxy_rasbora`.** Dark blue body with pearl spots (`pattern_type` 14), orange-and-black banded fins.
- [ ] **1152 [P2 S] `scissortail`.** Silver with a black-and-white patch on each tail lobe.
- [ ] **1153 [P2 S] `lambchop`.** Like the harlequin with a thinner, lamb-chop-shaped wedge and more orange.

### 12.5 Bottom dwellers

- [ ] **1154 [P2 S] `panda_cory`.** Cream body, black eye mask, black dorsal, black tail-base spot.
- [ ] **1155 [P2 S] `pygmy_cory`.** Silver with one black lateral line, very small, swims mid-water.
- [ ] **1156 [P2 S] `julii_cory`.** Fine black spots forming a net on the head and a line on the flank.
- [ ] **1157 [P2 S] `clown_loach`.** Orange with three broad black wedges, red fins.
- [ ] **1158 [P2 S] `yoyo_loach`.** Silver with dark reticulated bands that suggest letters.
- [ ] **1159 [P2 S] `panda_garra`.** Alternating cream and black bands, red-tinted fins.

### 12.6 Centrepiece and oddballs

- [ ] **1160 [P1 S] `halfmoon_betta`.** Tail spread to a half circle; colour grades from body through fin to a pale edge.
- [ ] **1161 [P2 S] `crowntail_betta`.** Fin rays extend past the webbing: alternate fin-edge voxels transparent for a spiked edge.
- [ ] **1162 [P2 S] `pearl_gourami`.** Brown-silver body covered in pearl dots, black lateral line, orange throat.
- [ ] **1163 [P2 S] `honey_gourami`.** Honey-gold body, dark throat and belly in males, yellow dorsal edge.
- [ ] **1164 [P2 S] `sparkling_gourami`.** Tiny, with rows of blue-green spangles and red-spotted fins.
- [ ] **1165 [P2 S] `paradise_fish`.** Alternating red and blue vertical bars, long forked red tail.
- [ ] **1166 [P2 S] `pea_puffer`.** Yellow-green with dark blotches, pale belly, independently moving eyes.
- [ ] **1167 [P2 S] `figure_eight_puffer`.** Dark back with yellow looping lines, white belly.
- [ ] **1168 [P2 S] `bumblebee_goby`.** Black and yellow broad bands on a tiny stout body.
- [ ] **1169 [P2 S] `dragon_goby`.** Long violet-grey body with gold blotches and a continuous fin fringe.
- [ ] **1170 [P2 S] `reedfish`.** Olive snake-like body, yellow belly, row of small dorsal finlets.
- [ ] **1171 [P2 S] `glass_cat`.** Transparent body: visible spine and silver gut sac, uses the translucent path.
- [ ] **1172 [P2 S] `upside_down_cat`.** Reverse countershading: dark belly, pale back, mottled brown.
- [ ] **1173 [P2 S] `synodontis`.** Dark body with pale spots, large adipose fin, long white-edged fins.
- [ ] **1174 [P2 S] `ropefish`.** Check it differs from `reedfish`: paler olive, more finlets, darker pectoral spot.
- [ ] **1175 [P2 S] `snakehead`.** Long body with chevron bands (`pattern_type` 12), ocellus on the tail, long dorsal.
- [ ] **1176 [P1 S] `flowerhorn`.** Large nuchal hump, red front half, row of black "flower" blotches along the lateral line, pearl spangles.

### 12.7 Morph sets, life stages, checks

- [ ] **1177 [P2 S] `FishMorphs.GUPPY`.** Each entry has a distinct tail pattern: solid, mosaic, snakeskin, half-black, grass, delta.
- [ ] **1178 [P2 S] `FishMorphs.ENDLER`.** Each entry has a different arrangement of the three neon colours.
- [ ] **1179 [P2 S] `FishMorphs.MOLLY`.** Entries differ in value as well as hue so they separate in monochrome.
- [ ] **1180 [P2 S] `FishMorphs.PLATY`.** Add wagtail (black fins) and mickey-mouse (three-spot tail base) patterns if missing.
- [ ] **1181 [P2 S] `FishMorphs.REEF`.** Each entry uses a hard two-colour split or bold bars typical of reef fish.
- [ ] **1182 [P2 S] Betta colour forms.** Solid, bicolour, butterfly (banded fins), marble: four forms selectable by morph.
- [ ] **1183 [P2 S] Discus colour forms.** Wild brown, turquoise, pigeon-blood red, snakeskin.
- [ ] **1184 [P2 S] Angelfish forms.** Silver, marble, koi (orange crown), black lace.
- [ ] **1185 [P2 S] Juvenile forms.** For oscar, clown_loach, frontosa and discus, the juvenile pattern differs from the adult as in life.
- [ ] **1186 [P2 S] Female forms.** For each species with `dimorphism > 0.3`, check the female in the portrait pair is believable and not a grey copy.
- [ ] **1187 [P2 S] Breeding dress.** For ram, krib, convict, firemouth: breeding colours intensify the named patch (belly, throat).
- [ ] **1188 [P3 S] Similar pairs.** Resolve look-alike pairs flagged by 1094: `neon_tetra`/`black_neon`, `harlequin_rasbora`/`lambchop`, `reedfish`/`ropefish`, `platy`/`sunset_platy`.
- [ ] **1189 [P3 S] Library descriptions.** Each species description in `species_shelf.gd` mentions the visible signature trait.
- [ ] **1190 [P3 S] Night colours per family.** Tetras pale, cichlids darken, catfish unchanged.
- [ ] **1191 [P3 S] Watercolor pass.** Portrait all species under the watercolor look; fix any whose signature disappears.
- [ ] **1192 [P3 S] Ink pass.** Under `ink`, each species keeps a readable silhouette and one accent.
- [ ] **1193 [P3 S] 12-px pass.** Tank-scale strip (1093) for all species.
- [ ] **1194 [P3 S] Blackwater pass.** All species under the `tea` water preset; reds and golds should glow.
- [ ] **1195 [P3 S] Reef light pass.** Reef species under `deep_blue` lighting.
- [ ] **1196 [P3 S] Roster sheet.** One sheet with all 76 for the wiki and store page.
- [ ] **1197 [P3 S] Icon set.** Residents panel icons generated from the portraits.
- [ ] **1198 [P3 S] Genome bounds.** A smoke asserts every species' colours stay within palette-safe saturation and value.
- [ ] **1199 [P3 S] Changelog.** One line per family reworked.
- [ ] **1200 [P3 S] Sign-off.** A final full-roster portrait committed under `marketing/`.
