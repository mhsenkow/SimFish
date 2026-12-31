# Read-only lighting rigs and tank preset catalogs for TankConfig.
extends RefCounted

const LIGHTING_PRESETS: Dictionary = {
	"sunny": {
		"label": "Window daylight",
		"global_intensity": 0.58, "global_warmth": 0.52,
		"tank_fixture_intensity": 0.36,
		"tank_fixture_color": Color(0.98, 0.96, 0.90),
		"tank_lights_on": false,
		"light_caustics": true,
		"sunset_drama": 0.62,
		"pp_vignette_strength": 0.20, "pp_bloom_strength": 0.62,
	},
	"cozy_shop": {
		"label": "Warm desk lamp",
		"global_intensity": 0.48, "global_warmth": 0.72,
		"tank_fixture_intensity": 0.56,
		"tank_fixture_color": Color(1.0, 0.90, 0.78),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.72,
		"pp_vignette_strength": 0.26, "pp_bloom_strength": 0.66,
	},
	"shop_display": {
		"label": "Shop display",
		"global_intensity": 0.44, "global_warmth": 0.48,
		"tank_fixture_intensity": 0.58,
		"tank_fixture_color": Color(0.94, 0.96, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.58,
		"pp_vignette_strength": 0.22, "pp_bloom_strength": 0.64,
	},
	"moonlit": {
		"label": "Moonlit room",
		"global_intensity": 0.34, "global_warmth": 0.28,
		"tank_fixture_intensity": 0.30,
		"tank_fixture_color": Color(0.84, 0.88, 0.94),
		"tank_lights_on": false,
		"moonlight_enabled": true, "moonlight_intensity": 0.42,
		"moonlight_color": Color(0.62, 0.72, 0.88),
		"sunset_drama": 0.82,
		"pp_vignette_strength": 0.28, "pp_bloom_strength": 0.58,
		"pp_bloom_threshold": 0.72,
	},
	"sunset": {
		"label": "Golden hour",
		"global_intensity": 0.54, "global_warmth": 0.76,
		"tank_fixture_intensity": 0.38,
		"tank_fixture_color": Color(1.0, 0.84, 0.70),
		"tank_lights_on": false,
		"sunset_drama": 0.88,
		"pp_vignette_strength": 0.32, "pp_bloom_strength": 0.72,
	},
	"storm": {
		"label": "Overcast day",
		"global_intensity": 0.42, "global_warmth": 0.46,
		"tank_fixture_intensity": 0.40,
		"tank_fixture_color": Color(0.92, 0.94, 0.98),
		"tank_lights_on": false,
		"light_caustics": false,
		"sunset_drama": 0.50,
		"pp_vignette_strength": 0.24, "dither_strength": 0.72,
		"pp_bloom_strength": 0.58,
	},
	"reef": {
		"label": "Reef LEDs",
		"global_intensity": 0.54, "global_warmth": 0.44,
		"tank_fixture_intensity": 0.66,
		"tank_fixture_color": Color(0.78, 0.88, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.52,
		"pp_bloom_threshold": 0.68, "pp_bloom_strength": 0.70,
	},
	"planted": {
		"label": "Planted tank",
		"global_intensity": 0.56, "global_warmth": 0.58,
		"tank_fixture_intensity": 0.60,
		"tank_fixture_color": Color(0.94, 0.98, 0.90),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.68,
		"pp_bloom_strength": 0.66,
	},
	"dim_warm": {
		"label": "Dim warm lamp",
		"global_intensity": 0.38, "global_warmth": 0.76,
		"tank_fixture_intensity": 0.48,
		"tank_fixture_color": Color(1.0, 0.86, 0.72),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.55,
		"pp_vignette_strength": 0.26, "pp_bloom_strength": 0.60,
	},
	# ---- Spot rig looks (scripts/lighting_rig.gd) ----
	# One lamp, a hard cone, and a room that goes black around it. These are
	# the presets the aimable-spot work exists for: everything above can only
	# change the light's colour and brightness, these change its SHAPE.
	"clip_spot_night": {
		"fixture_follow_day_cycle": false,
		"label": "Clip spot (dark room)",
		# The room is essentially off. What little global light remains is
		# window spill, and room_darkness crushes the rest to nothing.
		"global_intensity": 0.06, "global_warmth": 0.94,
		"room_darkness": 0.97,
		"ambient_floor": 0.0,
		# A single hot, very warm LED head - the bulb itself blows out.
		"tank_fixture_intensity": 1.15,
		"tank_fixture_color": Color(1.0, 0.84, 0.42),
		"tank_lights_on": true,
		"light_fixture": "gooseneck",
		"light_caustics": true,
		"light_volumetric": true,
		# Clamped over one corner and raking down and across, so the far
		# side of the tank falls out of the cone entirely.
		"spot_angle_deg": 30.0,
		"spot_attenuation": 2.6,
		"spot_offset_x": 0.55,
		"spot_offset_z": -0.15,
		# Aimed, not rotated: the lamp is clamped over the back-right corner
		# and pointed at a spot just left of centre on the substrate, so the
		# cone rakes down ACROSS the tank. Euler offsets could not express
		# this - added to the gooseneck's baked rake they pointed the beam
		# out through the back wall.
		"spot_tilt_deg": 0.0,
		"spot_yaw_deg": 0.0,
		"spot_aim_x": -0.22,
		"spot_aim_z": 0.30,
		# Shadows are what make the unlit half actually dark. Without them a
		# hard cone still lights everything it reaches and the drama is gone.
		"spot_shadows": true,
		"beam_strength": 1.65,
		"sunset_drama": 0.90,
		"pp_vignette_strength": 0.55, "pp_vignette_falloff": 1.9,
		"pp_bloom_threshold": 0.44, "pp_bloom_strength": 0.96,
	},
	"pendant_pool": {
		"label": "Pendant pool (dark room)",
		# Same darkness, different shape: a centred pendant dropping one
		# tight circular pool straight down, no rake. Proves the rig is a
		# system and not one hand-placed light.
		"global_intensity": 0.12, "global_warmth": 0.60,
		"room_darkness": 0.86,
		"ambient_floor": 0.0,
		"tank_fixture_intensity": 0.92,
		"tank_fixture_color": Color(1.0, 0.95, 0.86),
		"tank_lights_on": true,
		"light_fixture": "spotlight",
		"light_caustics": true,
		"light_volumetric": true,
		"spot_angle_deg": 24.0,
		"spot_attenuation": 3.2,
		"spot_offset_x": 0.0,
		"spot_offset_z": 0.0,
		"spot_tilt_deg": 0.0,
		"spot_yaw_deg": 0.0,
		"spot_shadows": true,
		"beam_strength": 1.45,
		"sunset_drama": 0.80,
		"pp_vignette_strength": 0.50, "pp_vignette_falloff": 1.8,
		"pp_bloom_threshold": 0.58, "pp_bloom_strength": 0.82,
	},
	# REAL_TANK_FIDELITY #164 — backlighting as a supported look (Tank B/C).
	"backlit_jungle": {
		"fixture_follow_day_cycle": false,
		"label": "Backlit jungle",
		"global_intensity": 0.32, "global_warmth": 0.82,
		"tank_fixture_intensity": 0.28,
		"tank_fixture_color": Color(1.0, 0.94, 0.82),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.86,
		"pp_vignette_strength": 0.34, "pp_bloom_strength": 0.74,
		"backlight_enabled": true,
		"backlight_intensity": 0.85,
		"backlight_color": Color(1.0, 0.62, 0.28),
	},
	"dawn_mist": {
		"label": "Dawn mist",
		"global_intensity": 0.28, "global_warmth": 0.78,
		"tank_fixture_intensity": 0.22,
		"tank_fixture_color": Color(1.0, 0.78, 0.62),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 1.55,
		"sunset_drama": 0.95,
		"pp_vignette_strength": 0.30, "pp_bloom_strength": 0.70,
	},
	"noon_spring": {
		"label": "Noon spring",
		"global_intensity": 0.72, "global_warmth": 0.48,
		"tank_fixture_intensity": 0.70,
		"tank_fixture_color": Color(0.98, 0.99, 0.96),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 0.85,
		"sunset_drama": 0.35,
		"pp_vignette_strength": 0.12, "pp_bloom_strength": 0.58,
	},
	"overcast": {
		"label": "Overcast",
		"global_intensity": 0.46, "global_warmth": 0.42,
		"tank_fixture_intensity": 0.18,
		"tank_fixture_color": Color(0.90, 0.93, 0.96),
		"tank_lights_on": true, "light_caustics": false,
		"light_volumetric": false, "beam_strength": 0.0,
		"sunset_drama": 0.25,
		"pp_vignette_strength": 0.16, "pp_bloom_strength": 0.40,
	},
	"candle": {
		"label": "Candle",
		"global_intensity": 0.08, "global_warmth": 0.88,
		"room_darkness": 0.82,
		"tank_fixture_intensity": 0.0,
		"tank_lights_on": false, "light_caustics": false,
		"light_volumetric": false,
		"accent1_enabled": true, "accent1_intensity": 0.85,
		"accent1_color": Color(1.0, 0.62, 0.28),
		"accent2_enabled": false,
		"sunset_drama": 0.40,
		"pp_vignette_strength": 0.48, "pp_bloom_strength": 0.55,
	},
	"aurora": {
		"label": "Aurora",
		"global_intensity": 0.16, "global_warmth": 0.32,
		"room_darkness": 0.55,
		"tank_fixture_intensity": 0.12,
		"tank_fixture_color": Color(0.70, 0.86, 0.95),
		"tank_lights_on": false, "light_caustics": true,
		"moonlight_enabled": true, "moonlight_intensity": 0.35,
		"accent1_enabled": true, "accent1_intensity": 0.7,
		"accent1_color": Color(0.45, 0.95, 0.62),
		"accent2_enabled": true, "accent2_intensity": 0.7,
		"accent2_color": Color(0.62, 0.38, 0.95),
		"sunset_drama": 0.70,
		"pp_vignette_strength": 0.34, "pp_bloom_strength": 0.72,
	},
	"deep_blue": {
		"label": "Deep blue",
		"global_intensity": 0.22, "global_warmth": 0.18,
		"room_darkness": 0.48,
		"tank_fixture_intensity": 0.85,
		"tank_fixture_color": Color(0.35, 0.55, 1.0),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": true, "beam_strength": 1.2,
		"sunset_drama": 0.30,
		"pp_vignette_strength": 0.36, "pp_bloom_strength": 0.66,
	},
	"gallery": {
		"label": "Gallery",
		"global_intensity": 0.62, "global_warmth": 0.50,
		"room_darkness": 0.72,
		"tank_fixture_intensity": 0.78,
		"tank_fixture_color": Color(0.96, 0.96, 0.98),
		"tank_lights_on": true, "light_caustics": true,
		"sunset_drama": 0.20,
		"pp_vignette_strength": 0.62, "pp_bloom_strength": 0.48,
	},
	"greenhouse": {
		"label": "Greenhouse",
		"global_intensity": 0.78, "global_warmth": 0.66,
		"tank_fixture_intensity": 0.42,
		"tank_fixture_color": Color(1.0, 0.96, 0.84),
		"tank_lights_on": true, "light_caustics": true,
		"light_volumetric": false,
		"sunset_drama": 0.55,
		"pp_vignette_strength": 0.14, "pp_bloom_strength": 0.60,
	},
	"streetlight": {
		"label": "Streetlight",
		"global_intensity": 0.18, "global_warmth": 0.94,
		"room_darkness": 0.35,
		"tank_fixture_intensity": 0.0,
		"tank_fixture_color": Color(1.0, 0.62, 0.22),
		"tank_lights_on": false, "light_caustics": false,
		"moonlight_enabled": true, "moonlight_intensity": 0.15,
		"moonlight_color": Color(1.0, 0.62, 0.28),
		"sunset_drama": 0.50,
		"pp_vignette_strength": 0.40, "pp_bloom_strength": 0.52,
	},
}


const LIGHTING_RIG_DEFAULTS: Dictionary = {
	"fixture_follow_day_cycle": true,
	"light_fixture": "bar",
	"light_height": 1.4,
	"light_size": 0.75,
	"room_darkness": 0.0,
	"spot_angle_deg": -1.0,
	"spot_attenuation": -1.0,
	"spot_offset_x": 0.0,
	"spot_offset_z": 0.0,
	"spot_tilt_deg": 0.0,
	"spot_yaw_deg": 0.0,
	"spot_aim_x": -999.0,
	"spot_aim_z": -999.0,
	"spot_shadows": false,
	"beam_strength": 1.0,
	"light_volumetric": true,
	"light_caustics": true,
	"accent1_enabled": false,
	"accent2_enabled": false,
	"moonlight_intensity": 0.4,
	"moonlight_color": Color(0.55, 0.70, 1.0),
	"backlight_enabled": false,
	"backlight_intensity": 0.0,
	# NB moonlight_enabled is deliberately absent: its declared default is
	# `true`, so listing it here would either be a no-op or silently turn
	# moonlight off for every preset that never mentioned it.
}


const TANK_PRESETS: Dictionary = {
	"empty": {
		"label": "Empty (build it yourself)",
		"stocking": {},
		"phenotype_spread": 0.0,
		"description": "A bare tank with substrate only - no plants, fauna, or hardscape. Used by the guided walkthrough so you stock everything by hand.",
	},
	"classic_community": {
		"label": "Classic community",
		"stocking": {
			"cardinal_tetra": 8, "neon_tetra": 6, "harlequin_rasbora": 6,
			"corydoras": 4, "platy": 4, "black_balloon_molly": 3,
			"otocinclus": 3, "shrimp": 8,
		},
		"phenotype_spread": 0.6,
		# Default Walstad jungle — every plant species at full density.
		"plant_palette": {
			"valli": 1.0, "crypt": 1.0, "red_stem": 1.0,
			"carpet": 1.0, "moss": 1.0, "java_fern": 1.0,
		},
		"hardscape_style": "default",
		# A branch that climbs and forks into the water column, not the flat
		# log arc: a Walstad tank's wood is the thing the fish weave through
		# and the moss and ferns grow on (REAL_TANK top-10 #7).
		"wood_form": "branch",
		"description": "A gentle beginner community: cardinal and neon tetras, harlequin rasboras, corydoras, platies, and a few black balloon mollies. Cherry shrimp clean up. No predators.",
	},
	"community": {
		"label": "Community (balanced)",
		"stocking": {
			"glassdart": 8, "guppy": 6, "platy": 4, "swordtail": 2,
			"corydoras": 4, "shrimp": 8,
		},
		"phenotype_spread": 1.0,
		"description": "Livebearers and a tetra school over a corydoras team. No betta, no puffer.",
	},
	"tetra_school": {
		"label": "Tetra school (peaceful)",
		"stocking": {
			"glassdart": 10, "neon_tetra": 10, "ember_tetra": 8,
			"rummy_nose": 6, "chili_rasbora": 8, "shrimp": 8,
		},
		"phenotype_spread": 0.5,
		"plant_palette": {
			"valli": 0.35, "crypt": 1.2, "red_stem": 2.4,
			"carpet": 1.5, "moss": 0.35, "java_fern": 0.45,
		},
		"plant_layout": {
			"mode": "dutch_rows",
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 1},
		},
		# Rows only: reeds and pad stalks cut straight across the streets.
		"surface_extras": false,
		"description": "Pure schoolers (tetras + danios) + dense shrimp colony. No apex.",
	},
	"apex_tank": {
		"label": "Apex predator + prey",
		"stocking": {
			"glassdart": 6, "guppy": 4, "mudsifter": 2,
			"betta": 1, "pufferfish": 1, "shrimp": 20,
		},
		"phenotype_spread": 0.8,
		# Sparse plants on the predator tank — leaves clean sight-lines
		# so the betta vs. puffer territorial chases read against the
		# substrate. Two mossy corners give shrimp + prey schools refuge.
		# Apex Den bloom-risk fix (#63): eco_complete is the richest substrate
		# ("algae risk"), so the sparse planting let nutrients run ahead of
		# uptake. More low-profile carpet + java fern soaks the excess without
		# cluttering the sight-lines the betta/puffer chases need.
		"plant_palette": {
			"valli": 0.3, "crypt": 0.6, "red_stem": 0.2,
			"carpet": 0.8, "moss": 1.2, "java_fern": 1.1,
		},
		"plant_layout": {
			"mode": "corner_refuge",
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 0},
		},
		"hardscape_style": "predator_corners",
		"description": "Lots of prey + a betta and a puffer claiming opposite corners. Two rock dens face each other across dark sand: a tall dragon-stone crag at the back, a low grey boulder cave at the front. The prey schools try to hold the open middle.",
		"terrain_relief": [
			{"x": -0.80, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": -0.75, "z": -0.70, "radius": 5, "mode": "raise"},
			{"x": 0.80, "z": 0.45, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(-0.50, -0.22), "yaw": 14.0, "scale": 2.00, "sink": 0.00},
			{"id": "dragon_spire", "xz": Vector2(-0.61, -0.06), "yaw": -38.0, "scale": 1.55, "sink": 0.06},
			{"id": "dragon_spire", "xz": Vector2(-0.40, -0.36), "yaw": 62.0, "scale": 1.45, "sink": 0.06},
			{"id": "spiderwood", "xz": Vector2(-0.34, -0.10), "yaw": 24.0, "scale": 1.70, "sink": 0.08},
			{"id": "cave_mouth", "xz": Vector2(0.50, 0.20), "yaw": -22.0, "scale": 1.60, "sink": 0.10},
			{"id": "boulder", "xz": Vector2(0.62, 0.32), "yaw": 18.0, "scale": 2.00, "sink": 0.12},
			{"id": "seiryu_stone", "xz": Vector2(0.62, 0.02), "yaw": 48.0, "scale": 1.80, "sink": 0.06},
			{"id": "boulder", "xz": Vector2(0.36, 0.40), "yaw": -30.0, "scale": 1.10, "sink": 0.25},
		],
	},
	"diverse": {
		"label": "Diverse founding stock",
		"stocking": {
			"glassdart": 8, "danio": 4, "guppy": 4, "killifish": 4,
			"mudsifter": 3, "corydoras": 3, "betta": 1, "shrimp": 12,
		},
		"phenotype_spread": 2.5,
		"description": "Wide phenotype spread + every species. Evolution diverges fast.",
	},
	"crazy": {
		"label": "Crazy evolution",
		"stocking": {
			"glassdart": 7, "danio": 5, "guppy": 5, "killifish": 4,
			"mudsifter": 4, "corydoras": 4, "angelfish": 2, "pufferfish": 2,
			"betta": 1, "shrimp": 20,
		},
		"phenotype_spread": 5.0,
		"description": "Extreme founder variation: oversized, elongated, and claw-heavy morphs from day one.",
	},
	"single_species": {
		"label": "Single species (clones)",
		"stocking": {"glassdart": 20, "shrimp": 8},
		"phenotype_spread": 0.0,
		"description": "All glassdarts start identical. Drift emerges slowly.",
	},
	"exotic_mix": {
		"label": "Exotic mix (full reef)",
		"stocking": {
			"killifish": 5, "guppy": 6, "danio": 6, "pufferfish": 1,
			"angelfish": 2, "corydoras": 4, "shrimp": 14,
		},
		"phenotype_spread": 1.2,
		"description": "All 6 new species, no glassdart/betta. Angelfish centerpiece + puffer.",
	},
	"showcase": {
		"label": "Showcase tank",
		"stocking": {
			"angelfish": 2, "dwarf_gourami": 2, "killifish": 4,
			"guppy": 6, "corydoras": 4, "otocinclus": 3,
			"bristlenose_pleco": 1, "shrimp": 14,
		},
		"phenotype_spread": 0.8,
		# Every plant type at moderate density so the showcase has the
		# whole catalogue of leaf forms (ribbon, paddle, lance, needle,
		# moss, paddle-epiphyte) visible at once.
		"plant_palette": {
			"valli": 0.85, "crypt": 1.0, "red_stem": 1.2,
			"carpet": 1.8, "moss": 1.3, "java_fern": 1.3,
		},
		"plant_layout": {
			"mode": "scatter",
			"extras": {"spirals": 4, "branch_ferns": 6, "hydra": 2, "marimo": 2, "riccia": 3},
		},
		"hardscape_style": "twin_logs",
		"wood_form": "spider",
		"surface_extras": {"lily_pads": [0, 1], "nautilus": 0, "cattails": 0, "fractal_moss": [2, 4]},
		"terrain_relief": [
			# Central planted ridge runs front-to-back, with a small
			# foreground dip where the cory team patrols.
			{"x": 0.0,  "z": 0.0,  "radius": 5, "mode": "raise"},
			{"x": 0.0,  "z": 0.65, "radius": 3, "mode": "dig"},
		],
		"description": "Showcase of every behavior: angelfish + dwarf gourami pairs both incubate fry in their throats (visible bulge), defend territories from same-species rivals, and dance distinct courtship patterns. Killifish dart at the surface, guppies parallel-display, corydoras shuffle the substrate. Rosy stem bunches step up through crypts and carpet to a vallisneria wall, with a mossy spiderwood root branching across the open side.",
	},
	"custom": {
		"label": "Custom",
		"stocking": {},
		"phenotype_spread": 1.0,
		"description": "Set counts manually below.",
	},
	"reef": {
		"label": "Reef (saltwater)",
		"stocking": {
			"clownfish": 2, "yellow_tang": 1, "blue_hippo_tang": 1,
			"royal_gramma": 2, "green_chromis": 5, "firefish_goby": 2,
			"pajama_cardinal": 3, "shrimp": 3,
		},
		"phenotype_spread": 0.45,
		"substrate": "ocean_sand",
		"hardscape_style": "live_rock",
		"surface_extras": false,
		"description": "Twin live-rock bommies with a sand channel between them + mixed tropical school. Each fish unique. Plants replaced by corals.",
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(-0.58, -0.44), "yaw": 20.0, "scale": 2.0, "sink": 0.04},
			{"id": "boulder", "xz": Vector2(-0.42, -0.22), "yaw": -24.0, "scale": 2.0, "sink": 0.1},
			{"id": "boulder", "xz": Vector2(-0.64, -0.16), "yaw": 38.0, "scale": 1.8, "sink": 0.12},
			{"id": "coral_arch", "xz": Vector2(-0.46, -0.02), "yaw": 16.0, "scale": 1.6, "sink": 0.42},
			{"id": "dragon_spire", "xz": Vector2(0.6, -0.16), "yaw": -150.0, "scale": 1.5, "sink": 0.06},
			{"id": "boulder", "xz": Vector2(0.46, 0.0), "yaw": 14.0, "scale": 1.8, "sink": 0.1},
			{"id": "coral_arch", "xz": Vector2(0.58, 0.26), "yaw": -28.0, "scale": 1.3, "sink": 0.45},
		],
	},
	# ---- Scenario-specific presets ----
	# Tightly-curated stocking dicts that pair with the new-tank scenario
	# picker. Each is shaped around what THAT scenario wants to show off.
	# Pico reef — a single hosting clownfish plus a couple of tiny reef morphs.
	# The full "reef" preset's 16-fish school suffocated a 4×4×5 pico overnight
	# (dawn O2 crash); a real nano runs a very light bioload. Warmth-driven
	# bleaching stays as the intended tutorial challenge.
	"nano_reef": {
		"label": "Nano reef (pico)",
		"stocking": {
			"clownfish": 2, "firefish_goby": 1, "watchman_goby": 1,
		},
		"phenotype_spread": 0.35,
		"substrate": "ocean_sand",
		"hardscape_style": "live_rock",
		"surface_extras": false,
		"description": "Pico reef cube — very light bioload; warmth-management bleaching tutorial.",
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(-0.36, -0.34), "yaw": -14.0, "scale": 2.0, "sink": 0.0},
			{"id": "dragon_spire", "xz": Vector2(-0.18, -0.2), "yaw": 150.0, "scale": 1.5, "sink": 0.1},
			{"id": "boulder", "xz": Vector2(-0.44, -0.12), "yaw": 28.0, "scale": 1.6, "sink": 0.12},
			{"id": "boulder", "xz": Vector2(-0.02, -0.08), "yaw": -18.0, "scale": 1.3, "sink": 0.15},
			{"id": "coral_arch", "xz": Vector2(-0.26, 0.06), "yaw": 12.0, "scale": 1.2, "sink": 0.46},
			{"id": "pebble", "xz": Vector2(0.1, 0.12), "yaw": 40.0, "scale": 1.8, "sink": 0.1},
		],
	},
	"polyp_lab": {
		"label": "Polyp lab (no fish)",
		# Zero fish — the showcase here is the sessile + microfauna layer.
		# Heavy shrimp colony so the scavenger loop reads, but the visual
		# centerpiece is the freshwater hydra polyps (hydra_fresh coral
		# form) that world.gd auto-seeds on eco_complete substrate.
		"stocking": {"shrimp": 24},
		"phenotype_spread": 1.4,
		# Visual signature: a single moss-and-needle-grass tuft in the
		# middle of the sphere, no other plants — keeps the polyps and
		# clams visually dominant but with a green island for life. A
		# mossy bonsai driftwood gives the island its height: bare wood
		# quantizes to the same grey as the wall behind it.
		# Fishless-tank O2 fix (#64): no aeration means plant photosynthesis is
		# the only thing carrying the shrimp colony through the pre-dawn O2
		# trough, so the moss-and-grass island is denser than purely cosmetic.
		"plant_palette": {
			"carpet": 0.0, "moss": 0.0, "java_fern": 0.0,
			"valli": 0.0, "crypt": 0.0, "red_stem": 0.0,
		},
		"plant_layout": {
			"mode": "central_island",
			"island_radius": 1.35,
			"island_carpet": 14,
			"island_moss": 6,
			"hydra_min_center_dist": 1.55,
			"hydra_edge_bias": 0.62,
			"clam_min_center_dist": 1.35,
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 11, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "polyp_jar",
		"terrain_relief": [
			# Central low mound where the polyps gather, ringed by a
			# shallow trough so the eye reads it as an "island".
			{"x": 0.0, "z": 0.0, "radius": 3, "mode": "raise"},
			{"x": 0.0, "z": 1.6, "radius": 2, "mode": "dig"},
			{"x": 0.0, "z": -1.6, "radius": 2, "mode": "dig"},
		],
		"description": "Fishless biosphere: dense cherry shrimp colony + freshwater hydra polyps + filter-feeding clams. A single island of moss, grass and a mossy bonsai driftwood in the middle gives shrimp cover; the rest is open substrate.",
		"starter_objects": [
			{"id": "bonsai_tree", "xz": Vector2(-0.06, 0.04), "yaw": 16.0, "scale": 2.0, "sink": 0.0},
			{"id": "bonsai_tree", "xz": Vector2(0.14, -0.12), "yaw": -140.0, "scale": 1.4, "sink": 0.06},
			{"id": "moss_ball", "xz": Vector2(0.2, 0.12), "yaw": 0.0, "scale": 2.0, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(0.28, -0.02), "yaw": 0.0, "scale": 1.4, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(-0.24, 0.16), "yaw": 0.0, "scale": 1.6, "sink": 0.05},
			{"id": "shell_bed", "xz": Vector2(0.04, 0.24), "yaw": 24.0, "scale": 1.5, "sink": 0.06},
		],
	},
	"iwagumi_school": {
		"label": "Iwagumi (two schools)",
		# Two peaceful schools and a small cleanup crew.
		"stocking": {"cardinal_tetra": 12, "chili_rasbora": 8, "shrimp": 4},
		"phenotype_spread": 0.2,
		# Pure carpet — no stem plants, no rosettes. The negative space
		# carries the composition.
		"plant_palette": {
			"valli": 0.0, "crypt": 0.0, "red_stem": 0.0,
			"carpet": 0.85, "moss": 0.0, "java_fern": 0.0,
		},
		"plant_layout": {
			"mode": "carpet_only",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "iwagumi",
		"surface_extras": false,
		"terrain_relief": [
			# Two gentle dunes on either side of the central stone
			# arrangement, classic Iwagumi composition.
			{"x": -0.45, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.55, "z": 0.0, "radius": 5, "mode": "raise"},
		],
		# The named stones: main (oyaishi), its lower companion, and a
		# counterweight across the open sand. Tall enough to stand clear of
		# the carpet, where the procedural stones sink into it. Dragon stone
		# backs the seiryu: its warm grey separates from the blue rear pane.
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(0.31, -0.20), "yaw": 160.0, "scale": 2.0, "sink": 0.18},
			{"id": "seiryu_stone", "xz": Vector2(0.27, -0.08), "yaw": 12.0, "scale": 1.7, "sink": 0.06},
			{"id": "seiryu_stone", "xz": Vector2(0.15, 0.02), "yaw": 196.0, "scale": 1.25, "sink": 0.14},
			{"id": "dragon_spire", "xz": Vector2(-0.45, -0.14), "yaw": 215.0, "scale": 1.4, "sink": 0.28},
			{"id": "seiryu_stone", "xz": Vector2(-0.41, -0.04), "yaw": 168.0, "scale": 1.0, "sink": 0.14},
		],
		"description": "Cardinal tetras and chili rasboras school over pale sand. A tall main stone and its companion stand right of centre, a third answers from the left, and a low carpet runs between them.",
	},
	"cichlid_pairs": {
		"label": "Cichlid pairs",
		# Two centerpiece pairs (angelfish + dwarf gourami) on a corydoras
		# bottom team. No schooling fish, no shrimp — territorial drama is
		# the entertainment.
		"stocking": {
			"angelfish": 2, "severum": 1, "ram": 2, "krib": 2, "corydoras": 4,
		},
		"phenotype_spread": 0.6,
		# Sword-like blade plants flanking the rocks, with epiphytic java
		# fern on the boulders. No dense back-wall valli forest — clean
		# sight-lines so you can watch the territorial chases.
		"plant_palette": {
			"valli": 0.45, "crypt": 0.8, "red_stem": 0.5,
			"carpet": 0.4, "moss": 0.6, "java_fern": 1.4,
		},
		"plant_layout": {
			"mode": "plateau_flank",
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 1},
		},
		"hardscape_style": "boulder_field",
		"terrain_relief": [
			# Two raised plateaus (the dominant pair's territories) with
			# a low trough running between them.
			{"x": -0.55, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.55, "z": 0.0, "radius": 4, "mode": "raise"},
			{"x":  0.0,  "z": 0.0, "radius": 3, "mode": "dig"},
		],
		# The dominant pair's outcrop on the left plateau, with a slate cave
		# at its foot; a single stone marks the rival territory.
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(-0.30, -0.18), "yaw": 24.0, "scale": 2.0, "sink": 0.04},
			{"id": "seiryu_stone", "xz": Vector2(-0.16, -0.30), "yaw": 200.0, "scale": 2.0, "sink": 0.14},
			{"id": "seiryu_stone", "xz": Vector2(-0.38, 0.02), "yaw": 150.0, "scale": 1.4, "sink": 0.12},
			{"id": "slate_cave", "xz": Vector2(-0.16, -0.04), "yaw": 24.0, "scale": 1.5, "sink": 0.06},
			{"id": "seiryu_stone", "xz": Vector2(0.40, -0.04), "yaw": -18.0, "scale": 1.5, "sink": 0.10},
		],
		"description": "Cichlids: an angelfish pair, a severum, rams, and kribs. Corydoras work the sand lane between a stacked outcrop with a slate cave and a lone rival stone.",
	},
	"blackwater_biotope": {
		"label": "Blackwater biotope",
		# Surface darts + bottom shufflers + small guppy mid-water school.
		# No betta/puffer — biotope is peaceful but ecologically rich.
		"stocking": {
			"killifish": 6, "corydoras": 5, "guppy": 4, "shrimp": 8,
		},
		"phenotype_spread": 1.1,
		# Sparse stems, lots of moss-on-driftwood, ribbon vallisneria
		# only at the back. The wood is the star.
		"plant_palette": {
			"valli": 0.8, "crypt": 0.4, "red_stem": 0.2,
			"carpet": 0.25, "moss": 1.6, "java_fern": 1.2,
		},
		"plant_layout": {
			"mode": "wood_moss",
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 0},
		},
		"hardscape_style": "blackwater_heavy_wood",
		"terrain_relief": [
			# Asymmetric: one side mounded (where the wood pile sits),
			# the other side dug down so leaf litter pools there.
			{"x": -0.45, "z": -0.30, "radius": 4, "mode": "raise"},
			{"x":  0.45, "z":  0.40, "radius": 3, "mode": "dig"},
		],
		# Pale roots in front of the dark trunk, so the wood reads through the
		# moss. The wood and leaves also leach tannin, which turns the water
		# amber instead of olive from the first minute.
		"starter_objects": [
			{"id": "spiderwood", "xz": Vector2(-0.26, 0.20), "yaw": 14.0, "scale": 2.0, "sink": 0.04},
			{"id": "spiderwood", "xz": Vector2(-0.12, 0.02), "yaw": 160.0, "scale": 2.0, "sink": 0.02},
			{"id": "leaf_pile", "xz": Vector2(0.28, 0.42), "yaw": 14.0, "scale": 2.0, "sink": 0.0},
			{"id": "leaf_pile", "xz": Vector2(0.46, 0.26), "yaw": -38.0, "scale": 1.8, "sink": 0.0},
		],
		"description": "Amazonian biotope: surface-darting killifish, bottom-sifting cory, livebearer guppies. Pale roots fan out below a mossy trunk, with a leaf-litter hollow to one side. Moss + java fern carpet the wood.",
	},
	"shrimp_sanctuary": {
		"label": "Shrimp sanctuary (nano planted)",
		# The pale spiderwood object is the focal branch; the procedural wood
		# stays a low stump so its limbs do not criss-cross mid-water.
		"wood_form": "stump",
		"stocking": {"shrimp": 22},
		"phenotype_spread": 1.0,
		"plant_palette": {
			"valli": 0.0, "crypt": 0.55, "red_stem": 0.0,
			"carpet": 1.90, "moss": 1.25, "java_fern": 0.65,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 1, "riccia": 2},
		},
		"hardscape_style": "polyp_jar",
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [5, 8]},
		# An explicit bed: the default back-high grade leaves this dark
		# substrate stepped into rows of black bricks along the front glass.
		"terrain_relief": [
			{"x": -0.45, "z": -0.35, "radius": 5, "mode": "raise"},
			{"x": 0.60, "z": -0.55, "radius": 4, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "spiderwood", "xz": Vector2(-0.28, 0.02), "yaw": 14.0, "scale": 2.0, "sink": 0.05},
			{"id": "cholla_wood", "xz": Vector2(0.22, 0.42), "yaw": -20.0, "scale": 1.50, "sink": 0.06},
			{"id": "shrimp_tubes", "xz": Vector2(0.44, 0.08), "yaw": -24.0, "scale": 1.50, "sink": 0.06},
			{"id": "moss_ball", "xz": Vector2(-0.02, 0.36), "yaw": 0.0, "scale": 1.70, "sink": 0.05},
		],
		"description": "Nano shrimp tank: dense Monte Carlo-style carpet, bucephalandra-like crypts on stones, Christmas moss, a pale spiderwood branch, cholla wood and clay tubes. No predator fish.",
	},
	# ---- Keeper reference tanks --------------------------------------------
	# The three presets below are modelled on real photographs of the tanks
	# this game is based on, not on aquascaping-magazine ideals. They exist
	# because the competition-scape presets above are all *finished* tanks —
	# swept substrate, no pest snails, no biofilm, no algae. Real tanks that
	# somebody actually lives with look different, and the look is worth
	# being able to reach on purpose. See docs/REAL_TANK_FIDELITY_200.md.
	"snail_bar": {
		"label": "Snail bar (gravel + stone)",
		# Almost no fish on purpose. In the reference photo the snails ARE
		# the livestock — big pond snails grazing the glass, Malaysian
		# trumpets ploughing the gravel, one small fish passing through.
		"stocking": {"guppy": 3, "shrimp": 4},
		"phenotype_spread": 0.7,
		# A gravel tank with an airstone and no CO2 grows very little. What
		# it does grow is a thin film of algae on everything, which is what
		# the snail population is actually eating.
		"plant_palette": {
			"valli": 0.20, "crypt": 0.35, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.90, "java_fern": 0.60,
		},
		"plant_layout": {
			"mode": "corner_refuge",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"hardscape_style": "boulder_field",
		"terrain_relief": [
			# The gravel banks up against the stone on the left and thins to
			# almost nothing at the front glass — that visible slope is what
			# makes the layered substrate cross-section readable.
			{"x": -0.60, "z": -0.20, "radius": 5, "mode": "raise"},
			{"x":  0.30, "z":  0.55, "radius": 3, "mode": "dig"},
		],
		"description": "A working snail tank, not a showpiece. Mixed pea gravel banked against one layered ochre stone, a fine-bubble airstone running a visible column, and a big grazing snail population doing the cleanup. Water is slightly hazy. Plants are incidental.",
	},
	"valli_jungle": {
		"label": "Vallisneria jungle (snail bed)",
		# Manzanita fan through the blades reads like the slender reference
		# wood; a low log disappears under the valli.
		"wood_form": "manzanita",
		# Livebearers + fry + a small mid-water school. The fry matter: in
		# the reference photo half the visible fish are juveniles hiding in
		# the blades, which is what makes the jungle read as *lived in*.
		"stocking": {"guppy": 6, "platy": 4, "black_balloon_molly": 4, "shrimp": 6},
		"phenotype_spread": 1.2,
		# Valli dominates everything. This is the one preset where a single
		# plant species is allowed to take the whole tank — the blades run
		# floor to surface and then bend and lie along it.
		"plant_palette": {
			"valli": 3.10, "crypt": 0.70, "red_stem": 0.0,
			"carpet": 0.15, "moss": 1.00, "java_fern": 0.55,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			# Off: the cleared lane split the jungle into two clumps in open water.
			"passage_clear": false,
			# Wall to wall, as in the photos.
			"valli_fill": 36,
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 0, "riccia": 1},
		},
		# Not twin_logs: that style runs the full three-island Iwagumi stone set
		# (the multiplier only gates it on or off), which put a row of grey
		# boulders along the front of a tank whose reference photo has none.
		# jungle_bed keeps the buried branch and scatters pebbles over the cap.
		"hardscape_style": "jungle_bed",
		# The surface belongs to the valli lying along it. Lily pads, cattails,
		# the nautilus and fractal moss read as props standing on a jungle.
		"surface_extras": false,
		# One hair algae / moss mound on the highest wood, as in the photos.
		"hair_mound_count": 1,
		# A ramshorn colony, not a mixed founder set: one morph at every size.
		"snail_morph": "red_ramshorn",
		"mystery_snails": 1,
		"terrain_relief": [
			# Soil mounded along the back where the valli runners are thickest,
			# with a shallow trough at the front where shells collect.
			{"x": -0.20, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x":  0.10, "z":  0.60, "radius": 4, "mode": "dig"},
		],
		"description": "Wall-to-wall vallisneria over a gravel-capped soil bed, with a ramshorn colony and a drift of empty shells collecting in the low spot at the front. Driftwood buried in the blades. Hair algae on the older leaves. Backlit warm.",
	},
	# The keeper's own tank (reference photos 1-4): a tall corner column in a
	# green room. Vallisneria floor to surface, a frogbit mat trailing long
	# red-brown root curtains, a glass apothecary cloche on the gravel with a
	# hair-algae mound on its lid, red ramshorns all over the glass, and a
	# crowd of livebearers packed under the surface with rummy-nose and ember
	# tetras lower down. Pink LED bar on top, a warm lamp behind the valli.
	"hex_jungle": {
		"label": "Hex jungle (the keeper's tank)",
		# Densest stocking of any preset, on purpose: in the photos the upper
		# third of the water is a crowd, and that crowd is what makes the tank
		# read as alive rather than scaped. The volume ratio doubles the fish
		# ceiling on a column this size, so this stays under the hard cap.
		"stocking": {
			# Authored at the pre-resize column (6.5 x 15); the scenario's
			# stocking_ref_dims scales these ~1.34x, landing near the photo's
			# crowd (~47 fish) without outrunning the sim tick.
			"endler": 12, "guppy": 8, "rummy_nose": 8, "ember_tetra": 7,
			"shrimp": 5,
		},
		# Used only when a key above is missing from SPECIES_LIBRARY (an older
		# build, or a species renamed): the tank keeps its crowd instead of
		# spawning a third of it.
		"stocking_fallback": {
			"endler": "guppy", "rummy_nose": "glassdart", "ember_tetra": "glassdart",
		},
		"phenotype_spread": 1.3,
		"plant_palette": {
			"valli": 3.40, "crypt": 0.50, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.80, "java_fern": 0.30,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 0, "riccia": 1},
			# Valli wall to wall: the background rows alone leave a hex
			# floor bare in front (see world._spawn_plants_for_layout).
			"valli_fill": 40,
		},
		# Glass cloche front-left, red-brown pebbles over the gravel cap, no
		# stone islands and no driftwood in frame.
		"hardscape_style": "cloche_jar",
		"surface_extras": false,
		# The fuzzy mound sits on the cloche lid (photos 1, 2) and on the
		# highest pebble pile.
		"hair_mound_count": 2,
		"snail_morph": "red_ramshorn",
		"mystery_snails": 1,
		"terrain_relief": [
			# Soil banked up along the back where the valli is thickest.
			{"x":  0.20, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x": -0.35, "z":  0.45, "radius": 3, "mode": "dig"},
		],
		"description": "The keeper's own tank. A tall corner column in a green room: vallisneria floor to surface, a frogbit mat with long red-brown root curtains, a glass cloche on the gravel wearing a hair-algae mound, red ramshorns all over the glass. Endlers and guppies crowd the surface, rummy-nose and ember tetras hold lower. Pink LED on top, a warm lamp glowing through the blades from behind.",
	},
	"night_lamp": {
		"label": "Night lamp (one beam)",
		# The beam needs something with height to fall across, or it lights
		# gravel and nothing else.
		"wood_form": "branch",
		# Sparse on purpose. The subject is the light, not the livestock:
		# a handful of fish crossing the beam reads far better than a crowd,
		# because anything outside the cone is invisible anyway.
		# Guppy-dominant on purpose. Cardinal tetras (glassdart) are scarlet
		# and neon blue, which under a warm amber beam read as magenta and
		# fight the light. A livebearer colony in mixed morphs is what the
		# reference tanks actually hold, and the drab olive ones are what
		# make the tangerine ones read as bright.
		"stocking": {"guppy": 16, "shrimp": 12},
		"phenotype_spread": 1.0,
		# Tall ribbon leaves running floor-to-surface are what the beam is
		# for - they catch it edge-on and glow, and they throw the long
		# vertical shadows that make the unlit side read as dark.
		"plant_palette": {
			"valli": 2.60, "crypt": 0.45, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.85, "java_fern": 0.40,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 1, "riccia": 2},
		},
		"hardscape_style": "twin_logs",
		"terrain_relief": [
			{"x": -0.15, "z": -0.50, "radius": 4, "mode": "raise"},
		],
		"description": "A dark room and one clip-on lamp over the back right corner. Tall vallisneria floor to surface, a few catappa leaves gone soft and amber on the gravel, and a hard warm cone raking down through it. Everything the beam misses is black.",
	},
	"counter_nano": {
		"label": "Counter nano (floating garden)",
		# Deliberately understocked. The interest is the surface: duckweed,
		# salvinia and a hyacinth rosette trailing roots into the column.
		"stocking": {"shrimp": 8, "chili_rasbora": 6, "bumblebee_goby": 3},
		"phenotype_spread": 0.9,
		# Epiphytes on the hardscape, nothing rooted in open substrate, and
		# a heavy floating layer. Riccia carries the surface mat.
		"plant_palette": {
			"valli": 0.0, "crypt": 0.3, "red_stem": 0.0,
			"carpet": 0.35, "moss": 1.50, "java_fern": 0.95,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 1, "riccia": 9},
		},
		"hardscape_style": "iwagumi",
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 5]},
		# The photo's one upright stone and one wood branch.
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(-0.26, -0.10), "yaw": 18.0, "scale": 2.0, "sink": 0.06},
			{"id": "spiderwood", "xz": Vector2(0.10, -0.04), "yaw": 24.0, "scale": 2.0, "sink": 0.04},
		],
		"terrain_relief": [
			{"x":  0.15, "z": -0.35, "radius": 3, "mode": "raise"},
		],
		"description": "Small rimless cube on a bathroom counter under a clip-on gooseneck LED. Chili rasboras and bumblebee gobies under a floating mat. One upright stone, one branch, moss, duckweed.",
	},
	"livebearer_show": {
		"label": "Livebearer show",
		"stocking": {
			"guppy": 12, "endler": 6, "platy": 4, "swordtail": 3,
			"black_balloon_molly": 3, "shrimp": 6,
		},
		"phenotype_spread": 1.1,
		"description": "Fancy guppies, endlers, platies, swordtails, and black balloon mollies. The colony is the point.",
	},
	"molly_tank": {
		"label": "Balloon molly tank",
		"stocking": {"black_balloon_molly": 8, "gold_balloon_molly": 4, "sailfin_molly": 2},
		"phenotype_spread": 0.4,
		"description": "Black and gold balloon mollies, plus a pair of sailfins.",
	},
	"angel_tank": {
		"label": "Angelfish tank",
		"stocking": {"angelfish": 4, "neon_tetra": 10, "corydoras": 4},
		"phenotype_spread": 0.35,
		"description": "A small angelfish group with neon tetras as dither and corydoras on the floor.",
	},
	"mbuna_rift": {
		"label": "Mbuna rift",
		"stocking": {"yellow_lab": 4, "demasoni": 4, "acei": 5},
		"phenotype_spread": 0.25,
		"hardscape_style": "boulder_field",
		"surface_extras": false,
		"description": "Rock-lake mbuna only: yellow labs, demasoni, and acei. No tetras, no plants they can uproot.",
	},
	"discus_planted": {
		"label": "Discus planted",
		"stocking": {"discus": 5, "rummy_nose": 8, "corydoras": 4},
		"phenotype_spread": 0.3,
		"description": "A slow discus group, a rummy-nose dither school, and corydoras.",
	},
	"betta_tank": {
		"label": "Betta tank",
		"stocking": {"halfmoon_betta": 1, "shrimp": 6},
		"phenotype_spread": 0.1,
		"description": "One halfmoon betta and a few shrimp. No other fish.",
	},
	"pea_puffer_tank": {
		"label": "Pea puffer planted",
		"stocking": {"pea_puffer": 3, "shrimp": 8},
		"phenotype_spread": 0.2,
		"description": "A few pea puffers in plants. They are hunters, not community fish.",
	},
	"cory_tank": {
		"label": "Cory species tank",
		"stocking": {"corydoras": 5, "panda_cory": 5, "sterbai_cory": 4, "pygmy_cory": 8, "julii_cory": 4},
		"phenotype_spread": 0.3,
		"description": "Corydoras of several kinds, including pygmies that leave the floor.",
	},
	"oscar_tank": {
		"label": "Oscar tank",
		"stocking": {"oscar": 1},
		"phenotype_spread": 0.1,
		"description": "A single oscar. Nothing else it can eat.",
	},
	"hillstream_creek": {
		"label": "Hillstream creek",
		"stocking": {"hillstream_loach": 4, "panda_garra": 3, "otocinclus": 4},
		"phenotype_spread": 0.2,
		"description": "Current-loving grazers: hillstream loaches, panda garra, and otos.",
	},
	"gar_tank": {
		"label": "Gar tank",
		"stocking": {"freshwater_gar": 1, "danio": 6},
		"phenotype_spread": 0.2,
		"description": "One freshwater gar and a fast dither school. Not a community tank.",
	},
	"mated_oscars": {
		"label": "Mated Oscar pair",
		"stocking": {"oscar": 2},
		"phenotype_spread": 0.12,
		"hardscape_style": "predator_corners",
		"wood_form": "stump",
		"plant_palette": {
			"valli": 0.25, "crypt": 0.20, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.35, "java_fern": 0.65,
		},
		"plant_layout": {"mode": "corner_refuge"},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "Two mated Oscars claiming a spacious dark-wood and slate tank.",
		"terrain_relief": [
			{"x": 0.75, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": 0.70, "z": -0.65, "radius": 5, "mode": "raise"},
			{"x": -0.80, "z": -0.80, "radius": 6, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(0.46, -0.38), "yaw": -12.0, "scale": 2.00, "sink": 0.00},
			{"id": "seiryu_stone", "xz": Vector2(0.58, -0.28), "yaw": 34.0, "scale": 1.90, "sink": 0.05},
			{"id": "seiryu_stone", "xz": Vector2(0.34, -0.42), "yaw": 60.0, "scale": 1.50, "sink": 0.10},
			{"id": "slate_cave", "xz": Vector2(0.36, -0.14), "yaw": -32.0, "scale": 1.80, "sink": 0.05},
			{"id": "slate_cave", "xz": Vector2(0.58, -0.02), "yaw": 38.0, "scale": 1.40, "sink": 0.10},
			{"id": "boulder", "xz": Vector2(0.47, 0.04), "yaw": -35.0, "scale": 1.20, "sink": 0.22},
			{"id": "spiderwood", "xz": Vector2(-0.58, -0.10), "yaw": 18.0, "scale": 2.00, "sink": 0.04},
		],
	},
	"mated_rams": {
		"label": "Mated dwarf cichlids",
		"stocking": {"ram": 2, "neon_tetra": 8, "panda_cory": 4},
		"phenotype_spread": 0.18,
		"hardscape_style": "twin_logs",
		"wood_form": "manzanita",
		"plant_palette": {
			"valli": 0.65, "crypt": 0.90, "red_stem": 0.35,
			"carpet": 0.55, "moss": 0.85, "java_fern": 0.80,
		},
		"plant_layout": {"mode": "plateau_flank"},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A bonded pair of rams guarding flat spawning slate beneath fanned manzanita wood, with neon tetras and panda corys.",
		"terrain_relief": [
			{"x": 0.60, "z": -0.60, "radius": 7, "mode": "raise"},
			{"x": 0.60, "z": -0.60, "radius": 4, "mode": "raise"},
			{"x": -0.80, "z": -0.80, "radius": 6, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "slate_cave", "xz": Vector2(-0.30, 0.06), "yaw": 14.0, "scale": 2.00, "sink": 0.06},
			{"id": "slate_cave", "xz": Vector2(-0.50, -0.20), "yaw": -24.0, "scale": 1.70, "sink": 0.04},
			{"id": "boulder", "xz": Vector2(-0.12, -0.14), "yaw": 30.0, "scale": 1.40, "sink": 0.20},
			{"id": "spiderwood", "xz": Vector2(0.44, -0.36), "yaw": -28.0, "scale": 2.00, "sink": 0.04},
			{"id": "mopani_stump", "xz": Vector2(0.50, -0.16), "yaw": 20.0, "scale": 1.70, "sink": 0.10},
			{"id": "clay_pot", "xz": Vector2(0.28, 0.14), "yaw": -26.0, "scale": 1.70, "sink": 0.14},
			{"id": "leaf_pile", "xz": Vector2(0.06, 0.34), "yaw": 12.0, "scale": 1.60, "sink": 0.00},
		],
	},
	"pea_puffer_shoal": {
		"label": "Five pea puffers",
		"stocking": {"pea_puffer": 5, "shrimp": 6},
		"phenotype_spread": 0.18,
		"hardscape_style": "jungle_bed",
		"wood_form": "spider",
		"plant_palette": {
			"valli": 1.60, "crypt": 2.20, "red_stem": 0.90,
			"carpet": 2.20, "moss": 1.40, "java_fern": 1.15,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"valli_fill": 18,
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 2, "riccia": 3},
		},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A lively shoal of five pea puffers weaving through dense sightline-breaking plants.",
		"starter_objects": [
			{"id": "spiderwood", "xz": Vector2(-0.34, 0.06), "yaw": 22.0, "scale": 2.0, "sink": 0.05},
			{"id": "spiderwood", "xz": Vector2(-0.18, -0.16), "yaw": 170.0, "scale": 1.7, "sink": 0.05},
			{"id": "coconut_hut", "xz": Vector2(0.36, 0.14), "yaw": -20.0, "scale": 1.6, "sink": 0.08},
			{"id": "moss_ball", "xz": Vector2(0.06, 0.34), "yaw": 0.0, "scale": 2.0, "sink": 0.08},
			{"id": "moss_ball", "xz": Vector2(0.14, 0.24), "yaw": 60.0, "scale": 1.4, "sink": 0.08},
			{"id": "hollow_log", "xz": Vector2(0.36, 0.46), "yaw": 14.0, "scale": 1.6, "sink": 0.10},
			{"id": "moss_ball", "xz": Vector2(-0.46, 0.46), "yaw": 20.0, "scale": 2.0, "sink": 0.10},
			{"id": "leaf_pile", "xz": Vector2(-0.12, 0.44), "yaw": 12.0, "scale": 1.6, "sink": 0.0},
		],
	},
	"fancy_goldfish_zen": {
		"label": "Fancy goldfish courtyard",
		"stocking": {"bubble_eye_goldfish": 2, "fantail_goldfish": 3},
		"phenotype_spread": 0.15,
		"hardscape_style": "iwagumi",
		"plant_palette": {
			"valli": 0.35, "crypt": 0.45, "red_stem": 0.0,
			"carpet": 0.15, "moss": 0.55, "java_fern": 0.95,
		},
		"plant_layout": {
			"mode": "corner_refuge",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 3, "riccia": 0},
		},
		"surface_extras": false,
		"description": "Bubble-eye and fantail goldfish cruising an open pebbled courtyard, past a torii gate, a lit stone lantern and a seated meditator.",
		"starter_objects": [
			{"id": "torii", "xz": Vector2(0.20, -0.20), "yaw": -12.0, "scale": 2.00, "sink": 0.00},
			{"id": "stone_lantern", "xz": Vector2(0.62, 0.08), "yaw": -16.0, "scale": 2.00, "sink": 0.00},
			{"id": "buddha_statue", "xz": Vector2(-0.50, -0.06), "yaw": 22.0, "scale": 2.00, "sink": 0.00},
			{"id": "bonsai_tree", "xz": Vector2(0.50, -0.40), "yaw": 10.0, "scale": 2.00, "sink": 0.00},
			{"id": "moss_ball", "xz": Vector2(0.36, 0.20), "yaw": 0.0, "scale": 1.80, "sink": 0.08},
			{"id": "moss_ball", "xz": Vector2(-0.36, 0.08), "yaw": 0.0, "scale": 1.50, "sink": 0.08},
			{"id": "pebble", "xz": Vector2(0.18, 0.04), "yaw": 20.0, "scale": 2.00, "sink": 0.10},
			{"id": "pebble", "xz": Vector2(0.10, 0.26), "yaw": 70.0, "scale": 1.80, "sink": 0.10},
		],
	},
	"clownfish_tang_reef": {
		"label": "Clownfish & tang reef",
		"stocking": {"clownfish": 2, "yellow_tang": 1},
		"phenotype_spread": 0.10,
		"substrate": "ocean_sand",
		"hardscape_style": "live_rock",
		"surface_extras": false,
		"description": "A mated pair of ocellaris clownfish and a yellow tang patrolling a sunlit coral arch.",
		"starter_objects": [
			{"id": "coral_arch", "xz": Vector2(0.2, -0.02), "yaw": -24.0, "scale": 2.0, "sink": 0.0},
			{"id": "boulder", "xz": Vector2(0.03, -0.24), "yaw": 20.0, "scale": 1.8, "sink": 0.1},
			{"id": "dragon_spire", "xz": Vector2(-0.02, -0.46), "yaw": -160.0, "scale": 1.9, "sink": 0.04},
			{"id": "boulder", "xz": Vector2(0.38, 0.12), "yaw": -34.0, "scale": 1.7, "sink": 0.14},
			{"id": "coral_arch", "xz": Vector2(0.4, -0.3), "yaw": 10.0, "scale": 1.5, "sink": 0.4},
			{"id": "pebble", "xz": Vector2(0.12, 0.24), "yaw": 30.0, "scale": 2.0, "sink": 0.1},
		],
	},
	"clown_loach_river": {
		"label": "Clown loach riverbed",
		"stocking": {"clown_loach": 5, "panda_cory": 5, "rummy_nose": 10},
		"phenotype_spread": 0.20,
		"hardscape_style": "boulder_field",
		"wood_form": "log",
		"plant_palette": {
			"valli": 0.90, "crypt": 0.65, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.80, "java_fern": 0.90,
		},
		"plant_layout": {"mode": "ridge_strip", "passage_clear": true},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "Five clown loaches and panda corys foraging along a sand channel between two banks of river cobbles, beneath rummy-nose tetras.",
		"terrain_relief": [
			{"x": -0.90, "z": -0.80, "radius": 8, "mode": "raise"},
			{"x": -0.90, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": -0.85, "z": -0.70, "radius": 7, "mode": "raise"},
			{"x": -0.85, "z": -0.60, "radius": 6, "mode": "raise"},
			{"x": -0.90, "z": 0.10, "radius": 6, "mode": "raise"},
			{"x": 0.90, "z": -0.80, "radius": 8, "mode": "raise"},
			{"x": 0.90, "z": -0.75, "radius": 7, "mode": "raise"},
			{"x": 0.90, "z": -0.70, "radius": 6, "mode": "raise"},
			{"x": 0.90, "z": 0.10, "radius": 5, "mode": "raise"},
			{"x": 0.00, "z": -0.70, "radius": 3, "mode": "dig"},
			{"x": 0.00, "z": -0.10, "radius": 3, "mode": "dig"},
			{"x": 0.00, "z": 0.50, "radius": 3, "mode": "dig"},
		],
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(-0.60, -0.50), "yaw": 20.0, "scale": 2.00, "sink": 0.00},
			{"id": "seiryu_stone", "xz": Vector2(-0.48, -0.60), "yaw": -35.0, "scale": 1.70, "sink": 0.00},
			{"id": "boulder", "xz": Vector2(-0.50, -0.36), "yaw": -30.0, "scale": 2.00, "sink": 0.05},
			{"id": "boulder", "xz": Vector2(-0.62, -0.24), "yaw": 15.0, "scale": 2.00, "sink": 0.08},
			{"id": "boulder", "xz": Vector2(-0.40, -0.20), "yaw": 55.0, "scale": 1.60, "sink": 0.12},
			{"id": "boulder", "xz": Vector2(-0.52, -0.02), "yaw": -20.0, "scale": 2.00, "sink": 0.15},
			{"id": "boulder", "xz": Vector2(-0.62, 0.22), "yaw": 35.0, "scale": 1.70, "sink": 0.18},
			{"id": "boulder", "xz": Vector2(-0.42, 0.12), "yaw": 70.0, "scale": 1.20, "sink": 0.20},
			{"id": "spiderwood", "xz": Vector2(-0.38, -0.42), "yaw": -15.0, "scale": 2.00, "sink": 0.00},
			{"id": "hollow_log", "xz": Vector2(-0.26, -0.02), "yaw": 34.0, "scale": 2.00, "sink": 0.08},
			{"id": "seiryu_stone", "xz": Vector2(0.60, -0.56), "yaw": -25.0, "scale": 2.00, "sink": 0.00},
			{"id": "seiryu_stone", "xz": Vector2(0.48, -0.62), "yaw": 40.0, "scale": 1.50, "sink": 0.00},
			{"id": "boulder", "xz": Vector2(0.50, -0.38), "yaw": 20.0, "scale": 2.00, "sink": 0.08},
			{"id": "boulder", "xz": Vector2(0.62, -0.22), "yaw": -40.0, "scale": 2.00, "sink": 0.10},
			{"id": "boulder", "xz": Vector2(0.40, -0.26), "yaw": 10.0, "scale": 1.50, "sink": 0.15},
			{"id": "boulder", "xz": Vector2(0.54, 0.02), "yaw": 60.0, "scale": 2.00, "sink": 0.15},
			{"id": "boulder", "xz": Vector2(0.63, 0.28), "yaw": -10.0, "scale": 1.50, "sink": 0.20},
			{"id": "boulder", "xz": Vector2(0.40, 0.02), "yaw": 35.0, "scale": 1.10, "sink": 0.22},
			{"id": "spiderwood", "xz": Vector2(0.44, -0.50), "yaw": 110.0, "scale": 1.80, "sink": 0.00},
			{"id": "pleco_cave", "xz": Vector2(0.44, 0.28), "yaw": -35.0, "scale": 2.00, "sink": 0.08},
			{"id": "pebble", "xz": Vector2(-0.12, -0.36), "yaw": 20.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.26, -0.10), "yaw": -40.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(-0.26, 0.36), "yaw": 65.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.22, 0.44), "yaw": 10.0, "scale": 1.80, "sink": 0.05},
		],
	},
	"betta_blackwater": {
		"label": "Halfmoon betta sanctuary",
		"stocking": {"halfmoon_betta": 1, "shrimp": 8},
		"phenotype_spread": 0.10,
		"hardscape_style": "blackwater_heavy_wood",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 0.50, "crypt": 0.70, "red_stem": 0.0,
			"carpet": 0.25, "moss": 1.40, "java_fern": 1.10,
		},
		"plant_layout": {
			"mode": "wood_moss",
			"extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 1, "riccia": 4},
		},
		"surface_extras": {"lily_pads": [4, 6], "nautilus": 0, "cattails": [0, 1], "fractal_moss": [4, 7]},
		"description": "A single show halfmoon betta in a calm, tannin-warm desktop jungle.",
		"starter_objects": [
			{"id": "betta_hammock", "xz": Vector2(0.26, -0.10), "yaw": -20.0, "scale": 1.90, "sink": 0.00},
			{"id": "catappa_bark", "xz": Vector2(-0.06, 0.30), "yaw": -112.0, "scale": 1.50, "sink": 0.06},
			{"id": "leaf_pile", "xz": Vector2(0.14, 0.34), "yaw": 15.0, "scale": 1.70, "sink": 0.00},
			{"id": "leaf_pile", "xz": Vector2(0.44, 0.18), "yaw": -40.0, "scale": 1.50, "sink": 0.00},
		],
	},
	"discus_cathedral": {
		"label": "Discus cathedral",
		"stocking": {"discus": 5, "cardinal_tetra": 12, "panda_cory": 5},
		"phenotype_spread": 0.16,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 2.00, "crypt": 0.45, "red_stem": 0.20,
			"carpet": 0.10, "moss": 0.90, "java_fern": 0.85,
		},
		"plant_layout": {"mode": "ridge_strip", "passage_clear": true},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "Five royal discus gliding slowly past a stone arch raised between ruined columns, above cardinal tetras and panda corys.",
		"terrain_relief": [
			{"x": -0.08, "z": -0.70, "radius": 6, "mode": "island"},
			{"x": -0.08, "z": -0.90, "radius": 5, "mode": "island"},
			{"x": -0.08, "z": -0.90, "radius": 5, "mode": "island"},
		],
		"starter_objects": [
			{"id": "ruin_column", "xz": Vector2(-0.23, 0.14), "yaw": 18.0, "scale": 2.00, "sink": 0.02},
			{"id": "ruin_column", "xz": Vector2(0.11, 0.14), "yaw": 18.0, "scale": 2.00, "sink": 0.02},
			{"id": "ruin_column", "xz": Vector2(-0.23, -0.18), "yaw": 18.0, "scale": 2.00, "sink": 0.00},
			{"id": "ruin_column", "xz": Vector2(0.11, -0.18), "yaw": 18.0, "scale": 2.00, "sink": 0.00},
			{"id": "arch", "xz": Vector2(-0.06, -0.55), "yaw": 18.0, "scale": 2.00, "sink": 0.00},
		],
	},
	"apisto_harem": {
		"label": "Apistogramma harem",
		"stocking": {"apisto": 4, "ember_tetra": 10},
		"phenotype_spread": 0.14,
		"hardscape_style": "blackwater_heavy_wood",
		"wood_form": "spider",
		"plant_palette": {
			"valli": 1.10, "crypt": 1.30, "red_stem": 0.0,
			"carpet": 0.15, "moss": 1.30, "java_fern": 1.00,
		},
		"plant_layout": {"mode": "wood_moss"},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A dwarf cichlid harem claiming coconut-shell and clay-pot caves in warm leaf-litter blackwater beneath ember tetras.",
		"terrain_relief": [
			{"x": -0.66, "z": -0.40, "radius": 7, "mode": "raise"},
			{"x": -0.66, "z": -0.40, "radius": 4, "mode": "raise"},
			{"x": 0.66, "z": -0.45, "radius": 7, "mode": "raise"},
			{"x": 0.66, "z": -0.45, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "coconut_hut", "xz": Vector2(-0.46, 0.04), "yaw": -14.0, "scale": 2.00, "sink": 0.02},
			{"id": "coconut_hut", "xz": Vector2(0.46, -0.02), "yaw": -22.0, "scale": 2.00, "sink": 0.02},
			{"id": "clay_pot", "xz": Vector2(0.06, 0.18), "yaw": -16.0, "scale": 1.70, "sink": 0.08},
			{"id": "spiderwood", "xz": Vector2(-0.56, -0.38), "yaw": 20.0, "scale": 2.00, "sink": 0.04},
			{"id": "leaf_pile", "xz": Vector2(-0.22, 0.34), "yaw": 0.0, "scale": 1.80, "sink": 0.00},
			{"id": "leaf_pile", "xz": Vector2(0.32, 0.36), "yaw": 40.0, "scale": 1.70, "sink": 0.00},
			{"id": "leaf_pile", "xz": Vector2(0.02, -0.14), "yaw": -30.0, "scale": 1.80, "sink": 0.00},
		],
	},
	"kuhli_noodle_den": {
		"label": "Kuhli loach noodle den",
		"stocking": {"kuhli_loach": 8, "harlequin_rasbora": 10, "shrimp": 6},
		"phenotype_spread": 0.18,
		"hardscape_style": "twin_logs",
		"wood_form": "log",
		"plant_palette": {
			"valli": 0.60, "crypt": 0.85, "red_stem": 0.0,
			"carpet": 0.35, "moss": 1.00, "java_fern": 0.85,
		},
		"plant_layout": {"mode": "corner_refuge"},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "Eight banded kuhli loaches weaving through a den of side-by-side hollow logs on soft river sand under a shoal of harlequin rasboras.",
		"terrain_relief": [
			{"x": -0.62, "z": -0.45, "radius": 8, "mode": "raise"},
			{"x": -0.60, "z": -0.45, "radius": 6, "mode": "raise"},
			{"x": -0.66, "z": -0.70, "radius": 4, "mode": "raise"},
			{"x": 0.85, "z": -0.80, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "hollow_log", "xz": Vector2(-0.60, 0.04), "yaw": -66.0, "scale": 2.00, "sink": 0.00},
			{"id": "hollow_log", "xz": Vector2(-0.36, 0.10), "yaw": -76.0, "scale": 2.00, "sink": 0.00},
			{"id": "hollow_log", "xz": Vector2(-0.14, 0.16), "yaw": -56.0, "scale": 1.70, "sink": 0.04},
			{"id": "hollow_log", "xz": Vector2(-0.48, -0.42), "yaw": 10.0, "scale": 2.00, "sink": 0.00},
			{"id": "boulder", "xz": Vector2(-0.14, -0.32), "yaw": -30.0, "scale": 1.80, "sink": 0.08},
			{"id": "pleco_cave", "xz": Vector2(0.44, 0.06), "yaw": 20.0, "scale": 2.00, "sink": 0.04},
			{"id": "boulder", "xz": Vector2(0.60, -0.16), "yaw": 40.0, "scale": 1.60, "sink": 0.12},
			{"id": "leaf_pile", "xz": Vector2(0.18, 0.38), "yaw": 10.0, "scale": 1.70, "sink": 0.00},
		],
	},
	"hillstream_rapid": {
		"label": "Hillstream loach rapid",
		"stocking": {"hillstream_loach": 6, "white_cloud": 6, "danio": 6},
		"phenotype_spread": 0.15,
		"hardscape_style": "boulder_field",
		"plant_palette": {
			"valli": 0.55, "crypt": 0.20, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.65, "java_fern": 0.45,
		},
		"plant_layout": {"mode": "corner_refuge"},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "Six hillstream loaches grazing a run of cobbles that steps down from a stony bank in a fast, shallow, oxygen-rich river tank.",
		"terrain_relief": [
			{"x": -0.95, "z": -0.80, "radius": 8, "mode": "raise"},
			{"x": -0.45, "z": -0.40, "radius": 5, "mode": "raise"},
			{"x": 0.70, "z": -0.95, "radius": 4, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(-0.60, -0.52), "yaw": 18.0, "scale": 2.00, "sink": 0.00},
			{"id": "seiryu_stone", "xz": Vector2(-0.45, -0.60), "yaw": -30.0, "scale": 1.50, "sink": 0.05},
			{"id": "boulder", "xz": Vector2(-0.62, -0.18), "yaw": 40.0, "scale": 2.00, "sink": 0.08},
			{"id": "boulder", "xz": Vector2(-0.47, -0.32), "yaw": -20.0, "scale": 1.90, "sink": 0.05},
			{"id": "boulder", "xz": Vector2(-0.52, 0.08), "yaw": 62.0, "scale": 1.40, "sink": 0.20},
			{"id": "boulder", "xz": Vector2(-0.34, -0.30), "yaw": 12.0, "scale": 2.00, "sink": 0.10},
			{"id": "boulder", "xz": Vector2(-0.36, 0.02), "yaw": -35.0, "scale": 1.70, "sink": 0.18},
			{"id": "boulder", "xz": Vector2(-0.22, -0.12), "yaw": 25.0, "scale": 1.50, "sink": 0.15},
			{"id": "boulder", "xz": Vector2(-0.20, 0.20), "yaw": -12.0, "scale": 1.90, "sink": 0.18},
			{"id": "boulder", "xz": Vector2(-0.07, 0.02), "yaw": 48.0, "scale": 1.20, "sink": 0.20},
			{"id": "boulder", "xz": Vector2(-0.02, 0.32), "yaw": 70.0, "scale": 1.40, "sink": 0.25},
			{"id": "boulder", "xz": Vector2(0.10, 0.12), "yaw": -28.0, "scale": 1.70, "sink": 0.20},
			{"id": "boulder", "xz": Vector2(0.20, 0.40), "yaw": 15.0, "scale": 1.80, "sink": 0.22},
			{"id": "boulder", "xz": Vector2(0.30, 0.18), "yaw": -50.0, "scale": 1.10, "sink": 0.25},
			{"id": "boulder", "xz": Vector2(0.40, 0.44), "yaw": 30.0, "scale": 1.40, "sink": 0.28},
			{"id": "boulder", "xz": Vector2(0.56, 0.50), "yaw": -15.0, "scale": 1.60, "sink": 0.28},
			{"id": "boulder", "xz": Vector2(0.50, 0.26), "yaw": 65.0, "scale": 0.80, "sink": 0.25},
			{"id": "pebble", "xz": Vector2(-0.44, 0.34), "yaw": 20.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(-0.10, -0.24), "yaw": -30.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.06, 0.54), "yaw": 70.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.22, -0.06), "yaw": 10.0, "scale": 1.80, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.42, 0.06), "yaw": -45.0, "scale": 2.00, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(0.64, 0.24), "yaw": 33.0, "scale": 1.80, "sink": 0.05},
			{"id": "pebble", "xz": Vector2(-0.30, 0.48), "yaw": -70.0, "scale": 1.60, "sink": 0.05},
			{"id": "slate_cave", "xz": Vector2(0.46, -0.46), "yaw": -18.0, "scale": 2.00, "sink": 0.05},
			{"id": "boulder", "xz": Vector2(0.60, -0.36), "yaw": 24.0, "scale": 1.30, "sink": 0.20},
		],
	},
	"shell_dweller_lake": {
		"label": "Tanganyika shell & rock lake",
		"stocking": {"frontosa": 2, "yellow_lab": 4, "demasoni": 4},
		"phenotype_spread": 0.14,
		"hardscape_style": "boulder_field",
		"plant_palette": {
			"valli": 0.15, "crypt": 0.0, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.10, "java_fern": 0.25,
		},
		"plant_layout": {
			"mode": "plateau_flank",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"surface_extras": false,
		"description": "Crisp pale sand and alkaline Rift Lake rockwork patrolled by striped frontosa and mbuna.",
		"terrain_relief": [
			{"x": 0.65, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": 0.65, "z": -0.70, "radius": 6, "mode": "raise"},
			{"x": 0.65, "z": -0.70, "radius": 4, "mode": "raise"},
			{"x": -0.85, "z": -0.80, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "seiryu_stone", "xz": Vector2(0.42, -0.42), "yaw": 8.0, "scale": 2.00, "sink": 0.00},
			{"id": "seiryu_stone", "xz": Vector2(0.55, -0.32), "yaw": -50.0, "scale": 1.80, "sink": 0.04},
			{"id": "seiryu_stone", "xz": Vector2(0.30, -0.40), "yaw": 70.0, "scale": 1.40, "sink": 0.08},
			{"id": "slate_cave", "xz": Vector2(0.36, -0.12), "yaw": -32.0, "scale": 1.80, "sink": 0.06},
			{"id": "slate_cave", "xz": Vector2(0.58, -0.02), "yaw": 40.0, "scale": 1.40, "sink": 0.10},
			{"id": "boulder", "xz": Vector2(0.47, 0.06), "yaw": 30.0, "scale": 1.20, "sink": 0.20},
			{"id": "seiryu_stone", "xz": Vector2(-0.58, -0.40), "yaw": 40.0, "scale": 1.90, "sink": 0.05},
			{"id": "boulder", "xz": Vector2(-0.44, -0.34), "yaw": -15.0, "scale": 1.60, "sink": 0.18},
			{"id": "shell_bed", "xz": Vector2(-0.30, 0.10), "yaw": 12.0, "scale": 2.00, "sink": 0.02},
			{"id": "shell_bed", "xz": Vector2(-0.10, 0.30), "yaw": -40.0, "scale": 1.50, "sink": 0.05},
		],
	},
	"sunken_ruins": {
		"label": "Sunken temple ruins",
		"stocking": {"cardinal_tetra": 16, "congo_tetra": 6, "bristlenose_pleco": 2},
		"phenotype_spread": 0.16,
		"hardscape_style": "boulder_field",
		"plant_palette": {
			"valli": 1.15, "crypt": 1.20, "red_stem": 0.40,
			"carpet": 1.80, "moss": 1.50, "java_fern": 1.20,
		},
		"plant_layout": {"mode": "ridge_strip"},
		"terrain_relief": [
			{"x": -0.35, "z": -0.55, "radius": 8, "mode": "raise"},
			{"x": -0.35, "z": -0.60, "radius": 6, "mode": "raise"},
		],
		"surface_extras": false,
		"description": "A stone temple doorway behind broken columns, a freestanding arch and spilled amphorae, all greening over as cardinal and congo tetras stream past.",
		"starter_objects": [
			{"id": "cave_mouth", "xz": Vector2(-0.22, -0.36), "yaw": 0.0, "scale": 2.00, "sink": 0.00},
			{"id": "ruin_column", "xz": Vector2(-0.42, -0.30), "yaw": 10.0, "scale": 2.00, "sink": 0.00},
			{"id": "ruin_column", "xz": Vector2(-0.03, -0.30), "yaw": -8.0, "scale": 2.00, "sink": 0.00},
			{"id": "ruin_column", "xz": Vector2(-0.50, 0.02), "yaw": 24.0, "scale": 2.00, "sink": 0.04},
			{"id": "ruin_column", "xz": Vector2(0.05, 0.04), "yaw": -16.0, "scale": 1.70, "sink": 0.10},
			{"id": "arch", "xz": Vector2(0.40, -0.30), "yaw": -14.0, "scale": 2.00, "sink": 0.00},
			{"id": "ruin_column", "xz": Vector2(0.60, -0.10), "yaw": 40.0, "scale": 1.50, "sink": 0.45},
			{"id": "ruin_column", "xz": Vector2(0.24, 0.10), "yaw": 70.0, "scale": 1.60, "sink": 0.50},
			{"id": "amphora", "xz": Vector2(0.16, 0.30), "yaw": 34.0, "scale": 1.80, "sink": 0.08},
			{"id": "amphora", "xz": Vector2(-0.32, 0.22), "yaw": -20.0, "scale": 1.40, "sink": 0.25},
		],
	},
	"tiger_barb_school": {
		"label": "Tiger barb storm",
		"stocking": {"tiger_barb": 9, "red_tail_shark": 1, "yoyo_loach": 4},
		"phenotype_spread": 0.18,
		"hardscape_style": "twin_logs",
		"wood_form": "manzanita",
		"plant_palette": {
			"valli": 1.10, "crypt": 0.70, "red_stem": 0.45,
			"carpet": 0.35, "moss": 0.85, "java_fern": 0.80,
		},
		"plant_layout": {"mode": "ridge_strip", "passage_clear": true},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A bold shoal of nine striped tiger barbs darting above a red-tail shark and four yoyo loaches.",
		"terrain_relief": [
			{"x": 0.75, "z": -0.70, "radius": 8, "mode": "raise"},
			{"x": 0.70, "z": -0.60, "radius": 5, "mode": "raise"},
			{"x": -0.80, "z": -0.80, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(0.42, -0.34), "yaw": 16.0, "scale": 2.00, "sink": 0.00},
			{"id": "dragon_spire", "xz": Vector2(0.54, -0.26), "yaw": -50.0, "scale": 1.70, "sink": 0.05},
			{"id": "dragon_spire", "xz": Vector2(0.32, -0.28), "yaw": 95.0, "scale": 1.40, "sink": 0.10},
			{"id": "dragon_spire", "xz": Vector2(0.46, -0.10), "yaw": 140.0, "scale": 1.10, "sink": 0.15},
			{"id": "mopani_stump", "xz": Vector2(-0.44, -0.20), "yaw": -22.0, "scale": 2.00, "sink": 0.08},
			{"id": "hollow_log", "xz": Vector2(-0.30, 0.12), "yaw": 24.0, "scale": 1.70, "sink": 0.10},
			{"id": "dragon_spire", "xz": Vector2(-0.58, -0.40), "yaw": 40.0, "scale": 1.30, "sink": 0.10},
		],
	},
	"flowerhorn_monolith": {
		"label": "Flowerhorn wet-pet showcase",
		"stocking": {"flowerhorn": 1},
		"phenotype_spread": 0.08,
		"hardscape_style": "iwagumi",
		"plant_palette": {
			"valli": 0.0, "crypt": 0.0, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.15, "java_fern": 0.0,
		},
		"plant_layout": {
			"mode": "carpet_only",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 0, "riccia": 0},
		},
		"surface_extras": false,
		"description": "One showpiece flowerhorn commanding an uncluttered bright-sand showcase with one towering dragon-stone monolith.",
		"terrain_relief": [
			{"x": -0.52, "z": -0.40, "radius": 8, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(-0.36, -0.24), "yaw": 14.0, "scale": 2.00, "sink": 0.00},
			{"id": "dragon_spire", "xz": Vector2(-0.46, -0.12), "yaw": -38.0, "scale": 1.45, "sink": 0.08},
			{"id": "dragon_spire", "xz": Vector2(-0.27, -0.30), "yaw": 62.0, "scale": 1.30, "sink": 0.08},
			{"id": "clay_pot", "xz": Vector2(0.44, 0.02), "yaw": -30.0, "scale": 1.90, "sink": 0.14},
		],
	},
	"angelfish_pillar": {
		"label": "Angelfish hex pillar",
		"stocking": {"angelfish": 4, "rummy_nose": 8},
		"phenotype_spread": 0.14,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 1.75, "crypt": 0.40, "red_stem": 0.0,
			"carpet": 2.00, "moss": 0.90, "java_fern": 0.80,
		},
		"plant_layout": {"mode": "ridge_strip", "passage_clear": true},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "Four tall angelfish and eight rummy-nose tetras circling a stepped dragon-stone pillar in a vertical hexagonal column.",
		"terrain_relief": [
			{"x": 0.00, "z": 0.00, "radius": 5, "mode": "island"},
			{"x": 0.00, "z": 0.00, "radius": 3, "mode": "island"},
			{"x": 0.00, "z": 0.00, "radius": 3, "mode": "island"},
			{"x": 0.00, "z": 0.00, "radius": 2, "mode": "island"},
			{"x": 0.00, "z": 0.00, "radius": 2, "mode": "island"},
		],
		"starter_objects": [
			{"id": "dragon_spire", "xz": Vector2(0.00, 0.00), "yaw": 24.0, "scale": 2.00, "sink": 0.02},
			{"id": "dragon_spire", "xz": Vector2(-0.15, 0.10), "yaw": -50.0, "scale": 1.90, "sink": 0.05},
			{"id": "dragon_spire", "xz": Vector2(0.15, 0.10), "yaw": 100.0, "scale": 1.80, "sink": 0.05},
			{"id": "dragon_spire", "xz": Vector2(0.02, -0.20), "yaw": 160.0, "scale": 1.90, "sink": 0.05},
			{"id": "dragon_spire", "xz": Vector2(0.02, 0.22), "yaw": 200.0, "scale": 1.30, "sink": 0.10},
		],
	},
	"betta_sorority": {
		"label": "Planted betta sorority",
		"stocking": {"betta": 5, "shrimp": 6},
		"phenotype_spread": 0.28,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 1.30, "crypt": 1.10, "red_stem": 1.20,
			"carpet": 1.40, "moss": 1.30, "java_fern": 1.10,
		},
		"plant_layout": {
			"mode": "scatter",
			"extras": {"spirals": 1, "branch_ferns": 2, "hydra": 0, "marimo": 2, "riccia": 3},
		},
		"surface_extras": {"lily_pads": [4, 6], "nautilus": 0, "cattails": [0, 1], "fractal_moss": [4, 7]},
		"description": "Five jewel-toned bettas weaving through lush sightline-breaking plants and cozy leaf perches.",
		"terrain_relief": [
			{"x": 0.70, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": 0.70, "z": -0.70, "radius": 5, "mode": "raise"},
			{"x": -0.80, "z": -0.80, "radius": 6, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "betta_hammock", "xz": Vector2(-0.36, 0.06), "yaw": 18.0, "scale": 1.90, "sink": 0.00},
			{"id": "betta_hammock", "xz": Vector2(0.10, -0.10), "yaw": -30.0, "scale": 1.60, "sink": 0.00},
			{"id": "coconut_hut", "xz": Vector2(0.34, 0.24), "yaw": -24.0, "scale": 1.80, "sink": 0.06},
			{"id": "moss_ball", "xz": Vector2(-0.10, 0.32), "yaw": 0.0, "scale": 1.60, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(0.02, 0.40), "yaw": 40.0, "scale": 1.10, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(-0.52, 0.30), "yaw": 0.0, "scale": 1.30, "sink": 0.05},
		],
	},
	"glass_catfish_twilight": {
		"label": "Ghost catfish twilight",
		"stocking": {"glass_cat": 8, "ember_tetra": 6},
		"phenotype_spread": 0.12,
		"hardscape_style": "twin_logs",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 1.10, "crypt": 0.55, "red_stem": 0.0,
			"carpet": 0.15, "moss": 1.00, "java_fern": 0.95,
		},
		"plant_layout": {"mode": "corner_refuge"},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "Eight translucent glass catfish hovering in unison around sunken logs and a spreading branch in moody twilight.",
		"terrain_relief": [
			{"x": -0.75, "z": -0.70, "radius": 8, "mode": "raise"},
			{"x": -0.75, "z": -0.70, "radius": 5, "mode": "raise"},
			{"x": 0.85, "z": -0.80, "radius": 5, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "hollow_log", "xz": Vector2(-0.34, -0.10), "yaw": 14.0, "scale": 2.00, "sink": 0.05},
			{"id": "hollow_log", "xz": Vector2(-0.02, -0.22), "yaw": -12.0, "scale": 1.90, "sink": 0.08},
			{"id": "mopani_stump", "xz": Vector2(-0.58, -0.36), "yaw": 30.0, "scale": 2.00, "sink": 0.05},
			{"id": "spiderwood", "xz": Vector2(-0.46, -0.40), "yaw": -25.0, "scale": 2.00, "sink": 0.00},
			{"id": "spiderwood", "xz": Vector2(0.56, -0.42), "yaw": 60.0, "scale": 1.60, "sink": 0.05},
			{"id": "catappa_bark", "xz": Vector2(0.34, 0.16), "yaw": -28.0, "scale": 1.60, "sink": 0.06},
			{"id": "leaf_pile", "xz": Vector2(0.08, 0.28), "yaw": 20.0, "scale": 1.60, "sink": 0.00},
		],
	},
	"killifish_moss_cube": {
		"label": "Killifish bonsai cube",
		"stocking": {"killifish": 6, "shrimp": 6},
		"phenotype_spread": 0.22,
		"hardscape_style": "jungle_bed",
		# The climbing form: a trunk with a moss canopy is the bonsai itself.
		"wood_form": "branch",
		"plant_palette": {
			"valli": 0.0, "crypt": 0.45, "red_stem": 0.25,
			"carpet": 1.70, "moss": 1.55, "java_fern": 0.70,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 2, "riccia": 2},
		},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "A jewel-box rimless cube built around a moss-canopy bonsai driftwood tree and vibrant killifish.",
		"starter_objects": [
			{"id": "moss_ball", "xz": Vector2(-0.04, 0.40), "yaw": 0.0, "scale": 2.0, "sink": 0.10},
			{"id": "moss_ball", "xz": Vector2(0.08, 0.30), "yaw": 50.0, "scale": 1.4, "sink": 0.08},
			{"id": "feeding_dish", "xz": Vector2(0.38, 0.38), "yaw": 0.0, "scale": 1.3, "sink": 0.04},
		],
	},
	"hatchetfish_canopy": {
		"label": "Amazon canopy stream",
		"stocking": {"marble_hatchetfish": 8, "panda_cory": 6},
		"phenotype_spread": 0.14,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 2.60, "crypt": 0.50, "red_stem": 0.0,
			"carpet": 0.15, "moss": 1.40, "java_fern": 1.40,
		},
		"plant_layout": {
			"mode": "ridge_strip",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 0, "riccia": 2},
		},
		"surface_extras": {"lily_pads": [12, 15], "nautilus": 0, "cattails": 0, "fractal_moss": [4, 7]},
		"description": "Eight silver hatchetfish skimming under a surface canopy of trailing vallisneria, lily pads and mossy branches while six panda corys patrol the leaf-strewn floor.",
		"starter_objects": [
			{"id": "hollow_log", "xz": Vector2(0.34, 0.08), "yaw": -18.0, "scale": 1.90, "sink": 0.12},
			{"id": "leaf_pile", "xz": Vector2(0.10, 0.24), "yaw": -14.0, "scale": 1.90, "sink": 0.00},
			{"id": "leaf_pile", "xz": Vector2(-0.12, 0.36), "yaw": 30.0, "scale": 1.50, "sink": 0.00},
		],
	},
	"jelly_cylinder": {
		"label": "360° cylinder showcase",
		"stocking": {"angelfish": 3, "neon_tetra": 12},
		"phenotype_spread": 0.14,
		"hardscape_style": "jungle_bed",
		"wood_form": "manzanita",
		"plant_palette": {
			"valli": 0.60, "crypt": 1.20, "red_stem": 0.0,
			"carpet": 2.00, "moss": 1.00, "java_fern": 1.10,
		},
		"plant_layout": {"mode": "wood_moss"},
		"surface_extras": false,
		"description": "A dramatic 360-degree glass cylinder with three gliding angelfish circling a tall, forking driftwood tree above neon tetras.",
		"starter_objects": [
			{"id": "spiderwood", "xz": Vector2(-0.06, 0.04), "yaw": 18.0, "scale": 2.00, "sink": 0.04},
			{"id": "spiderwood", "xz": Vector2(0.10, -0.10), "yaw": 150.0, "scale": 1.70, "sink": 0.04},
			{"id": "seiryu_stone", "xz": Vector2(0.20, 0.14), "yaw": -20.0, "scale": 1.50, "sink": 0.12},
			{"id": "seiryu_stone", "xz": Vector2(-0.24, -0.08), "yaw": 40.0, "scale": 1.20, "sink": 0.15},
			{"id": "moss_ball", "xz": Vector2(0.04, 0.32), "yaw": 0.0, "scale": 1.60, "sink": 0.05},
			{"id": "glass_lily_pipe", "xz": Vector2(0.42, -0.40), "yaw": -45.0, "scale": 2.00, "sink": 0.00},
		],
	},
	"figure_eight_brackish": {
		"label": "Brackish figure-eight cove",
		"stocking": {"figure_eight_puffer": 3, "bumblebee_goby": 4},
		"phenotype_spread": 0.16,
		"hardscape_style": "twin_logs",
		"wood_form": "spider",
		"plant_palette": {
			"valli": 0.40, "crypt": 0.25, "red_stem": 0.0,
			"carpet": 0.0, "moss": 0.50, "java_fern": 0.85,
		},
		"plant_layout": {"mode": "corner_refuge"},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "Three inquisitive figure-eight puffers and four striped bumblebee gobies cruising a sandy mangrove cove.",
		"starter_objects": [
			{"id": "spiderwood", "xz": Vector2(-0.34, -0.16), "yaw": 18.0, "scale": 2.0, "sink": 0.05},
			{"id": "spiderwood", "xz": Vector2(-0.5, -0.34), "yaw": 130.0, "scale": 2.0, "sink": 0.05},
			{"id": "mopani_stump", "xz": Vector2(-0.4, -0.02), "yaw": 22.0, "scale": 2.0, "sink": 0.1},
			{"id": "slate_cave", "xz": Vector2(0.4, -0.14), "yaw": -18.0, "scale": 1.9, "sink": 0.06},
			{"id": "shell_bed", "xz": Vector2(0.1, 0.24), "yaw": 10.0, "scale": 1.8, "sink": 0.06},
		],
	},
	"pearl_gourami_palace": {
		"label": "Pearl gourami tea garden",
		"stocking": {"pearl_gourami": 4, "harlequin_rasbora": 12, "kuhli_loach": 4},
		"phenotype_spread": 0.16,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 0.75, "crypt": 0.95, "red_stem": 0.80,
			"carpet": 1.50, "moss": 1.25, "java_fern": 0.95,
		},
		"plant_layout": {
			"mode": "scatter",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 1, "riccia": 4},
		},
		"surface_extras": {"lily_pads": [4, 6], "nautilus": 0, "cattails": [0, 1], "fractal_moss": [4, 7]},
		"description": "Four lace-finned pearl gouramis drifting serenely over a planted tea garden: a wooden gate and seated statue on a raised terrace, two lit lanterns and a bonsai, with harlequin rasboras and kuhli loaches.",
		"terrain_relief": [
			{"x": 0.42, "z": -0.36, "radius": 6, "mode": "island"},
		],
		"starter_objects": [
			{"id": "torii", "xz": Vector2(0.30, -0.10), "yaw": 15.0, "scale": 2.00, "sink": 0.02},
			{"id": "buddha_statue", "xz": Vector2(0.27, -0.36), "yaw": 15.0, "scale": 1.70, "sink": 0.02},
			{"id": "stone_lantern", "xz": Vector2(0.06, 0.08), "yaw": 15.0, "scale": 1.70, "sink": 0.04},
			{"id": "stone_lantern", "xz": Vector2(0.55, -0.02), "yaw": 15.0, "scale": 1.70, "sink": 0.04},
			{"id": "bonsai_tree", "xz": Vector2(-0.46, 0.10), "yaw": 20.0, "scale": 2.00, "sink": 0.06},
		],
	},
	"swordtail_guppy_meadow": {
		"label": "Livebearer sunlit meadow",
		"stocking": {"swordtail": 4, "guppy": 8, "platy": 4},
		"phenotype_spread": 0.28,
		"hardscape_style": "jungle_bed",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 1.1, "crypt": 0.85, "red_stem": 1.1,
			"carpet": 2.4, "moss": 1.20, "java_fern": 0.80,
		},
		"plant_layout": {"mode": "scatter", "extras": {"spirals": 0, "branch_ferns": 2, "hydra": 0, "marimo": 3, "riccia": 4}},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A cheerful, beginner-friendly breeding meadow alive with flashing swordtails, fancy guppies, and plump platies.",
		"starter_objects": [
			{"id": "sponge_filter", "xz": Vector2(-0.38, -0.22), "yaw": 0.0, "scale": 1.0, "sink": 0.0},
			{"id": "cholla_wood", "xz": Vector2(0.24, 0.50), "yaw": 18.0, "scale": 2.0, "sink": 0.04},
			{"id": "moss_ball", "xz": Vector2(-0.16, 0.56), "yaw": 0.0, "scale": 2.0, "sink": 0.05},
		],
	},
	"severum_amazon": {
		"label": "Amazon severum driftwood",
		"stocking": {"severum": 2, "congo_tetra": 10, "bristlenose_pleco": 2},
		"phenotype_spread": 0.15,
		"hardscape_style": "blackwater_heavy_wood",
		"wood_form": "branch",
		"plant_palette": {
			"valli": 0.75, "crypt": 0.50, "red_stem": 0.0,
			"carpet": 0.10, "moss": 0.95, "java_fern": 1.10,
		},
		"plant_layout": {"mode": "plateau_flank"},
		"surface_extras": {"lily_pads": [2, 4], "nautilus": 0, "cattails": [0, 2], "fractal_moss": [4, 7]},
		"description": "A stately mated pair of severums cruising a wide South American driftwood scape with congo tetras and bristlenose plecos.",
		"terrain_relief": [
			{"x": -0.75, "z": -0.75, "radius": 8, "mode": "raise"},
			{"x": -0.70, "z": -0.70, "radius": 5, "mode": "raise"},
			{"x": 0.80, "z": -0.75, "radius": 6, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "mopani_stump", "xz": Vector2(-0.46, -0.34), "yaw": 16.0, "scale": 2.00, "sink": 0.06},
			{"id": "spiderwood", "xz": Vector2(-0.40, -0.40), "yaw": -20.0, "scale": 2.00, "sink": 0.02},
			{"id": "spiderwood", "xz": Vector2(-0.60, -0.16), "yaw": 48.0, "scale": 1.70, "sink": 0.06},
			{"id": "hollow_log", "xz": Vector2(-0.30, 0.06), "yaw": 16.0, "scale": 1.90, "sink": 0.10},
			{"id": "mopani_stump", "xz": Vector2(0.52, -0.30), "yaw": -24.0, "scale": 1.90, "sink": 0.08},
			{"id": "spiderwood", "xz": Vector2(0.60, -0.36), "yaw": 75.0, "scale": 1.60, "sink": 0.06},
			{"id": "clay_pot", "xz": Vector2(0.34, 0.24), "yaw": 18.0, "scale": 1.30, "sink": 0.14},
		],
	},
	"marimo_sphere_desk": {
		"label": "Desktop marimo & shrimp globe",
		"stocking": {"shrimp": 12},
		"phenotype_spread": 0.24,
		"hardscape_style": "polyp_jar",
		"plant_palette": {
			"valli": 0.0, "crypt": 0.20, "red_stem": 0.0,
			"carpet": 0.60, "moss": 1.35, "java_fern": 0.30,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 8, "riccia": 2},
		},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": [3, 6]},
		"description": "A serene glass desktop sphere built around velvety marimo moss balls, cholla wood, and a bustling colony of twelve shrimp.",
		"terrain_relief": [
			{"x": -0.10, "z": 0.42, "radius": 4, "mode": "raise"},
			{"x": 0.46, "z": -0.30, "radius": 3, "mode": "raise"},
		],
		# One big touching pile and a smaller pair: a lone 4 cm ball
		# disappears in this globe, a heap of them is the subject.
		"starter_objects": [
			{"id": "moss_ball", "xz": Vector2(-0.16, 0.40), "yaw": 0.0, "scale": 2.0, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(-0.01, 0.42), "yaw": 40.0, "scale": 1.75, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(-0.10, 0.53), "yaw": 80.0, "scale": 1.40, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(-0.30, 0.45), "yaw": 20.0, "scale": 1.55, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(0.34, 0.34), "yaw": 60.0, "scale": 1.90, "sink": 0.05},
			{"id": "moss_ball", "xz": Vector2(0.45, 0.41), "yaw": 10.0, "scale": 1.30, "sink": 0.05},
			{"id": "cholla_wood", "xz": Vector2(0.10, -0.08), "yaw": 24.0, "scale": 1.70, "sink": 0.04},
			{"id": "feeding_dish", "xz": Vector2(0.14, 0.52), "yaw": 0.0, "scale": 0.95, "sink": 0.04},
		],
	},
	"crane_marsh": {
		"label": "Crane Marsh",
		"description": "Chili rasboras cross a ribbon of open water between the red-crowned crane and a glowing lotus. Shrimp graze the grassy banks below.",
		"stocking": {"chili_rasbora": 10, "shrimp": 6},
		"phenotype_spread": 0.18,
		"hardscape_style": "iwagumi",
		"plant_palette": {
			"valli": 1.60, "crypt": 1.50, "red_stem": 0.0,
			"carpet": 2.40, "moss": 0.45, "java_fern": 0.25,
		},
		"plant_layout": {
			"mode": "ridge_strip", "passage_clear": true, "valli_fill": 4,
			"extras": {"spirals": 0, "branch_ferns": 0, "hydra": 0, "marimo": 0, "riccia": 4},
		},
		"surface_extras": {"lily_pads": 3, "nautilus": 0, "cattails": 6, "fractal_moss": 5},
		"terrain_relief": [
			{"x": -0.72, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x": 0.62, "z": -0.25, "radius": 3, "mode": "raise"},
			{"x": 0.04, "z": 0.35, "radius": 3, "mode": "dig"},
		],
		# Keep the sculptures in front of the two procedural stone groups.
		"starter_objects": [
			{"id": "porcelain_crane", "xz": Vector2(-0.18, 0.26), "yaw": -20.0, "scale": 2.0, "sink": 0.025},
			{"id": "lotus_lamp", "xz": Vector2(0.36, 0.50), "yaw": 12.0, "scale": 1.60, "sink": 0.04},
			# Mossy tussocks at the bird's feet.
			{"id": "moss_ball", "xz": Vector2(-0.34, 0.46), "yaw": 0.0, "scale": 1.80, "sink": 0.35},
			{"id": "moss_ball", "xz": Vector2(-0.42, 0.34), "yaw": 30.0, "scale": 1.40, "sink": 0.35},
			{"id": "moss_ball", "xz": Vector2(0.06, 0.56), "yaw": 60.0, "scale": 1.40, "sink": 0.35},
		],
	},
	"bronze_grotto": {
		"label": "Bronze Grotto",
		"description": "Red ramshorns and a gold mystery snail echo the bronze spiral on the gravel. Twelve shrimp browse the moss and cholla wood.",
		"stocking": {"shrimp": 12},
		"snail_morph": "red_ramshorn",
		"mystery_snails": 1,
		"phenotype_spread": 0.65,
		"hardscape_style": "polyp_jar",
		"plant_palette": {
			"valli": 0.0, "crypt": 0.90, "red_stem": 0.0,
			"carpet": 0.25, "moss": 1.40, "java_fern": 0.80,
		},
		"plant_layout": {
			"mode": "nano_planted",
			"extras": {"spirals": 0, "branch_ferns": 1, "hydra": 0, "marimo": 2, "riccia": 1},
		},
		"surface_extras": {"lily_pads": 0, "nautilus": 0, "cattails": 0, "fractal_moss": 5},
		"terrain_relief": [
			{"x": 0.65, "z": -0.55, "radius": 5, "mode": "raise"},
			{"x": -0.65, "z": -0.42, "radius": 3, "mode": "raise"},
		],
		"starter_objects": [
			{"id": "bronze_snail", "xz": Vector2(0.36, 0.46), "yaw": -158.0, "scale": 1.65, "sink": 0.04},
			{"id": "shrimp_tubes", "xz": Vector2(-0.48, 0.28), "yaw": 15.0, "scale": 1.40, "sink": 0.06},
			{"id": "cholla_wood", "xz": Vector2(-0.22, 0.60), "yaw": -18.0, "scale": 1.05, "sink": 0.06},
		],
	},
}
