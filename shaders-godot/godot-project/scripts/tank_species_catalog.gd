# Read-only core species library and silhouette identity keys for TankConfig.
extends RefCounted

const SPECIES_LIBRARY_CORE: Dictionary = {
	"glassdart": {
		"label": "Cardinal tetra",
		"description": "Mid-water schoolers. The signature neon-blue stripe runs the full body over a deep scarlet lower flank. Streamlined and fast.",
		"genome": {
			"species": "glassdart",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Cardinal tetra: the iconic two-tone flank. base_color is the
			# scarlet body, marking_color is the electric neon-blue dorsal
			# stripe, accent is a slightly deeper scarlet shadow on the lower
			# flank (pattern_type 4 paints upper=marking, lower=accent).
			"base_color": Color8(220, 32, 50),
			"marking_color": Color8(70, 185, 245),
			"accent_color": Color8(190, 26, 42),
			"adult_voxel_scale": 0.21,
			"size_potential": 0.95,
			"jaw_claw_size": 0.05,
			"max_age_s": 220.0,
			"max_speed": 2.0,
			"schooling_strength": 1.6,
			"separation_radius": 0.55,
			"herbivory": 0.4,
			"fecundity": 0.8,
			"clutch_size": 2,
			"preferred_y": 4.0,
			"body_elongation": 1.10,
			"body_depth_factor": 0.85,
			"swim_pattern": "school",
			"pattern_type": 4,                # two-tone band - blue over red
			"tail_shape": 0,                  # forked - signature tetra tail
			"eye_size_factor": 1.0,
			# Tetras have a distinctive adipose fin between the dorsal and
			# the tail. Combined with the slim torpedo body + deep fork it
			# makes them instantly recognisable as "tetra-shaped".
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 1.08,
		},
	},
	"mudsifter": {
		"label": "Mudsifter (kuhli-like)",
		"description": "Bottom-dweller. Banded orange + chocolate. Sifts substrate for detritus.",
		"genome": {
			"species": "mudsifter",
			"locomotion_type": "anguilliform",  # CREATURE_MOTION #331
			# Kuhli-loach inspired: bright orange with dark chocolate bands.
			"base_color": Color8(225, 130, 50),
			"accent_color": Color8(60, 35, 25),
			"adult_voxel_scale": 0.22,
			"size_potential": 1.15,
			"jaw_claw_size": 0.42,
			"max_age_s": 280.0,
			"max_speed": 1.2,
			"schooling_strength": 0.5,
			"separation_radius": 0.7,
			"herbivory": 1.0,
			"fecundity": 0.5,
			"clutch_size": 3,
			"preferred_y": 2.4,
			"body_elongation": 1.45,             # long snake-like loach body
			"body_depth_factor": 0.75,
			"head_proportion": 1.15,
			"pattern_type": 3,                  # vertical bars
			"swim_pattern": "shuffle",
			# Loach skeleton: long body, downturned mouth, barbels, small eyes
			# and a square paddle tail.
			"has_barbels": true,
			"mouth_orientation": 1,
			"eye_size_factor": 0.7,
			"ventral_profile": 0.75,            # flat bottom
			"back_arch": 1.0,
			"tail_shape": 3,                    # square paddle
			"snail_predator": true,             # loaches LOVE snails
			# Loaches are anguilliform - long tube body, no apparent
			# segmentation. Extra rear filler voxels close the gap
			# between the body and the tail peduncle.
			"body_shape": "anguilliform",
			"motion_glide_bias": 0.82,
			"motion_gait_bias": 0.92,
		},
	},
	"betta": {
		"label": "Betta (solo apex)",
		"description": "Solitary carnivore. Iridescent royal-blue with magenta finnage. Long sweeping arcs.",
		"genome": {
			"species": "betta",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Vibrant royal blue with hot magenta finnage; iridescent
			# turquoise marking flash on the flank.
			"base_color": Color8(28, 62, 210),
			"accent_color": Color8(245, 90, 180),
			"tail_color": Color8(132, 176, 255),
			"marking_color": Color8(70, 230, 210),
			"metallic_scales": true,
			"adult_voxel_scale": 0.28,
			"size_potential": 1.35,
			"jaw_claw_size": 0.38,
			"max_age_s": 420.0,
			"max_speed": 1.6,
			"schooling_strength": 0.0,
			"separation_radius": 1.0,
			"herbivory": 0.0,
			"fecundity": 0.0,
			"clutch_size": 0,
			"preferred_y": 3.8,
			"body_elongation": 0.92,
			"body_depth_factor": 1.22,
			"body_shape": "compressed",         # deep anabantid torso + billowing fins
			"fin_length_factor": 1.45,
			"dorsal_height_factor": 1.35,
			"tail_fork_depth": 0.7,
			"swim_pattern": "cruise",
			"tail_shape": 2,                    # lyre - long flowing trailing rays
			"eye_size_factor": 1.1,
			"back_arch": 1.15,                  # mild hump
			# Bettas have an anal fin almost as long as the body itself,
			# sweeping back behind them. Combined with the long lyre tail
			# and tall dorsal, the silhouette reads as "all flowing fin".
			"anal_fin_length_factor": 1.5,
			# Veil finnage: billowing trailing caudal/dorsal/anal drapery -
			# the unmistakable show-betta silhouette.
			"finnage": 1.6,
			# Labyrinth organ: bettas breathe atmospheric air at the surface.
			"labyrinth_breather": true,
			# Bettas are obligate territorial: alpha males relentlessly
			# chase any same-species intruder out of their zone. With one
			# betta per tank this rarely fires (no conspecific to chase),
			# but two bettas immediately reveal the behavior.
			"is_territorial": true,
			"motion_glide_bias": 0.78,
			"motion_gait_bias": 1.14,
		},
	},
	"killifish": {
		"label": "Killifish",
		"description": "Surface darter. Brilliant turquoise + orange. Short-lived, breeds prolifically.",
		"genome": {
			"species": "killifish",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Vivid turquoise body with hot orange accents.
			"base_color": Color8(28, 168, 156),
			"accent_color": Color8(18, 110, 120),
			"tail_color": Color8(255, 196, 36),
			"marking_color": Color8(198, 32, 28),
			"adult_voxel_scale": 0.14,
			"size_potential": 1.0,
			"jaw_claw_size": 0.14,
			"max_age_s": 150.0,
			"max_speed": 1.7,
			"schooling_strength": 0.4,
			"separation_radius": 0.5,
			"herbivory": 0.3,
			"fecundity": 1.6,
			"clutch_size": 3,
			"preferred_y": 5.2,
			"body_elongation": 1.20,
			"body_depth_factor": 0.85,
			"fin_length_factor": 1.25,
			"dorsal_height_factor": 1.15,
			"pattern_type": 2,
			"color_dot_count": 4,
			"swim_pattern": "dart",
			# Killifish skeleton: upturned mouth for surface feeding, big bug
			# eyes, slightly arched back, square paddle tail.
			"mouth_orientation": -1,
			"eye_size_factor": 1.35,
			"back_arch": 1.1,
			"tail_shape": 3,                    # square paddle
			"body_shape": "fusiform",
			# Subtle adipose fin sits between the dorsal and tail. Real
			# killifish have one - it reads as "this is not a tetra-tetra
			# but it shares the lineage." Helps differentiate from danios.
			"adipose_fin": true,
			"guards_clutch": true,
		},
	},
	"guppy": {
		"label": "Guppy",
		"description": "Dark slate body with a brilliant scarlet fan tail. Loose mid-water shoals.",
		"genome": {
			"species": "guppy",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Fancy guppies are the most colour-variable fish anyone keeps -
			# a real colony is orange next to black next to drab olive next
			# to snakeskin, all at once. mixed_morphs + the "guppy" palette
			# rolls a fresh colour per individual instead of rendering
			# thirty identical charcoal fish. It is colour-only: the body
			# plan, fan tail and finnage below are left alone (see
			# FishMorphs.restyles_body).
			"mixed_morphs": true,
			"morph_palette": "guppy",
			# Kept as the fallback for anything that skips the morph roll.
			"base_color": Color8(118, 112, 58),
			"accent_color": Color8(46, 34, 24),
			"tail_color": Color8(228, 58, 32),
			"marking_color": Color8(210, 150, 40),
			"dimorphic": true,                   # males flashy, females silver
			"adult_voxel_scale": 0.11,
			"size_potential": 1.10,
			"jaw_claw_size": 0.08,
			"max_age_s": 180.0,
			"max_speed": 1.5,
			"schooling_strength": 0.7,
			"separation_radius": 0.4,
			"herbivory": 0.6,
			"fecundity": 1.8,
			"clutch_size": 4,
			"preferred_y": 3.6,
			"body_elongation": 0.95,
			"body_depth_factor": 1.0,
			"body_shape": "fusiform",
			"fin_length_factor": 1.75,           # fancy fan tail
			"tail_fork_depth": 0.3,
			"pattern_type": 6,
			"finnage": 1.55,                     # fancy-male flowing fan tail
			"swim_pattern": "shoal",
			"tail_shape": 1,                     # fan - signature guppy
			"eye_size_factor": 1.05,
			"ventral_profile": 1.1,
			# Livebearer: real guppies are viviparous. Females carry fry
			# internally; sim_driver._lay_eggs branches on this flag to
			# spawn free-swimming fry directly instead of plant-laid eggs.
			"is_livebearer": true,
			# Females: olive-silver, near-clear tail, dark gravid spot - not
			# the generic grey, which read as a different, duller species.
			"female_color": Color8(150, 146, 116),
			"female_tail_color": Color8(198, 192, 162),
			"gravid_spot": true,
		},
	},
	"endler": {
		"label": "Endler's livebearer",
		"description": "Tiny, hot-coloured guppy cousin. Males flash orange, jet black and neon green; females stay plain olive-silver.",
		"genome": {
			"species": "endler",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Colour-only morph roll (FishMorphs.ENDLER), like the guppy:
			# the body plan below is kept for every individual.
			"mixed_morphs": true,
			"morph_palette": "endler",
			"base_color": Color8(255, 118, 36),
			"accent_color": Color8(16, 16, 18),
			"marking_color": Color8(28, 196, 84),
			"tail_color": Color8(255, 150, 50),
			"dimorphic": true,
			"is_livebearer": true,
			"female_color": Color8(148, 142, 112),
			"female_tail_color": Color8(192, 188, 160),
			"gravid_spot": true,
			"metallic_scales": true,             # the metallic sheen males carry
			"adult_voxel_scale": 0.085,          # smaller than a guppy
			"size_potential": 0.9,
			"jaw_claw_size": 0.06,
			"max_age_s": 170.0,
			"max_speed": 1.7,
			"schooling_strength": 0.8,
			"separation_radius": 0.35,
			"herbivory": 0.6,
			"fecundity": 1.9,
			"clutch_size": 3,
			"preferred_y": 4.4,
			"body_elongation": 0.92,
			"body_depth_factor": 0.95,
			"body_shape": "fusiform",
			"fin_length_factor": 1.05,           # short tail, unlike a fancy guppy
			"pattern_type": 7,                   # blotches in the accent colour
			"pattern_type_b": 2,
			"pattern_blend": 0.5,
			"swim_pattern": "shoal",
			"tail_shape": 2,                     # upper/lower rays: the sword
			"eye_size_factor": 1.1,
		},
	},
	"rummy_nose": {
		"label": "Rummy-nose tetra",
		"description": "Tightest schooler in the hobby. Silver body, blood-red head, black-and-white striped tail.",
		"genome": {
			"species": "rummy_nose",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			"base_color": Color8(214, 220, 214),
			"accent_color": Color8(188, 196, 190),
			"head_color": Color8(210, 28, 36),
			"tail_color": Color8(244, 246, 240),
			"marking_color": Color8(12, 12, 16),
			"caudal_stripes": true,
			"metallic_scales": true,
			"adult_voxel_scale": 0.15,
			"size_potential": 0.95,
			"jaw_claw_size": 0.04,
			"max_age_s": 240.0,
			"max_speed": 1.9,
			"schooling_strength": 1.8,           # the tightest school in the tank
			"separation_radius": 0.42,
			"herbivory": 0.4,
			"fecundity": 0.7,
			"clutch_size": 2,
			"preferred_y": 3.4,
			"body_elongation": 1.15,
			"body_depth_factor": 0.80,
			"swim_pattern": "school",
			"pattern_type": 0,
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.05,
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 1.05,
		},
	},
	"ember_tetra": {
		"label": "Ember tetra",
		"description": "Tiny glowing coal. Uniform orange-red all over, slightly see-through, in a loose shoal.",
		"genome": {
			"species": "ember_tetra",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Kept on the orange side of scarlet: at ~0.6 of albedo (a flank
			# out of the cone) 255,96,38 falls to the palette's red, while
			# this holds the hot orange entry.
			"base_color": Color8(255, 118, 28),
			"accent_color": Color8(255, 168, 52),
			"tail_color": Color8(255, 126, 40),
			"adult_voxel_scale": 0.09,
			"size_potential": 0.85,
			"jaw_claw_size": 0.03,
			"max_age_s": 200.0,
			"max_speed": 1.6,
			"schooling_strength": 1.3,
			"separation_radius": 0.38,
			"herbivory": 0.45,
			"fecundity": 0.9,
			"clutch_size": 2,
			"preferred_y": 3.8,
			"body_elongation": 1.0,
			"body_depth_factor": 0.95,
			"swim_pattern": "shoal",
			"pattern_type": 0,
			"tail_shape": 0,
			"eye_size_factor": 1.1,
			"adipose_fin": true,
			"body_shape": "fusiform",
			"motion_gait_bias": 0.98,
		},
	},
	"pufferfish": {
		"label": "Dwarf pufferfish",
		"description": "Round, slow, solitary. Lemon-yellow with dark spots. Meanders, hunts shrimp.",
		"genome": {
			"species": "pufferfish",
			"locomotion_type": "ostraciiform",  # CREATURE_MOTION #331
			# Bright lemon yellow with strong dark spots - high contrast.
			"base_color": Color8(255, 220, 60),
			"accent_color": Color8(50, 40, 25),
			"adult_voxel_scale": 0.22,
			"size_potential": 1.50,
			"jaw_claw_size": 0.72,
			"max_age_s": 360.0,
			"max_speed": 0.7,
			"schooling_strength": 0.0,
			"separation_radius": 1.3,
			"herbivory": 0.0,
			"fecundity": 0.15,
			"clutch_size": 1,
			"preferred_y": 3.0,
			"body_elongation": 0.65,
			"body_depth_factor": 1.55,
			"head_proportion": 1.25,
			"fin_length_factor": 0.55,
			"dorsal_height_factor": 0.6,
			"tail_fork_depth": 0.4,
			"pattern_type": 9,
			"color_dot_count": 4,
			"swim_pattern": "meander",
			# Puffer signature: HUGE bug eyes, round belly, square stubby tail,
			# no barbels, slight downward mouth (they sucker-mouth onto snails).
			"eye_size_factor": 1.55,
			"ventral_profile": 1.45,            # super round belly
			"back_arch": 1.05,
			"tail_shape": 3,                    # square paddle
			"snail_predator": true,             # puffer #1 snail killer
			# Globiform body - the puffer needs to read as a near-sphere,
			# not a stretched body with a bulgy belly. The body_shape
			# branch in fish.gd adds wraparound voxels (front + rear caps
			# and lateral cheeks) that close out the silhouette.
			"body_shape": "globiform",
			# Dwarf puffers are fiercely territorial in real life — they
			# claim a corner and chase out anything that tries to share it.
			"is_territorial": true,
		},
	},
	"danio": {
		"label": "Zebra danio",
		"description": "Fast top schooler. Iridescent silver with electric-blue stripes. Restless.",
		"genome": {
			"species": "danio",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Iridescent silver-cyan with electric blue lateral stripe.
			"base_color": Color8(232, 186, 48),
			"accent_color": Color8(16, 64, 210),
			"tail_color": Color8(228, 176, 42),
			"marking_color": Color8(12, 52, 180),
			"adult_voxel_scale": 0.15,
			"size_potential": 0.95,
			"jaw_claw_size": 0.04,
			"max_age_s": 200.0,
			"max_speed": 2.4,
			"schooling_strength": 1.8,
			"separation_radius": 0.45,
			"herbivory": 0.5,
			"fecundity": 1.0,
			"clutch_size": 3,
			"preferred_y": 4.6,
			"body_elongation": 1.30,
			"body_depth_factor": 0.75,
			"body_shape": "fusiform",
			"dorsal_height_factor": 0.85,         # low sleek dorsal — danio not killifish
			"pattern_type": 1,
			"metallic_scales": true,
			"swim_pattern": "school",
			"tail_shape": 0,                    # forked
			"eye_size_factor": 1.0,
		},
	},
	"corydoras": {
		"label": "Corydoras (armored cat)",
		"description": "Peppered bronze armor. Tight bottom group, shuffles between plants.",
		"genome": {
			"species": "corydoras",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Bronze cory with high-contrast dark peppering.
			"base_color": Color8(122, 136, 74),
			"accent_color": Color8(214, 206, 176),
			"adult_voxel_scale": 0.18,
			"size_potential": 1.05,
			"jaw_claw_size": 0.36,
			"max_age_s": 360.0,
			"max_speed": 0.9,
			"schooling_strength": 1.0,
			"separation_radius": 0.5,
			"herbivory": 0.95,
			"fecundity": 0.4,
			"clutch_size": 3,
			"preferred_y": 2.0,
			"body_elongation": 1.10,
			"body_depth_factor": 1.10,
			"body_width_factor": 1.12,
			"body_shape": "depressed",            # flat armored belly reads at a glance
			"head_proportion": 1.20,
			"pattern_type": 2,
			"color_dot_count": 3,
			"swim_pattern": "shuffle",
			# Cory signature: barbels under the mouth, armor plating, flat
			# bottom, small beady eyes, downturned sifter mouth, square tail.
			"has_barbels": true,
			"armor_plates": true,
			"mouth_orientation": 1,
			"eye_size_factor": 0.75,
			"ventral_profile": 0.70,            # flat
			"back_arch": 1.0,
			"tail_shape": 3,                    # square paddle
			"algae_grazer": true,               # corydoras graze algae + biofilm
			"guards_clutch": true,
		},
	},
	"angelfish": {
		"label": "Angelfish",
		"description": "Tall slow centerpiece. Pearl white with jet-black bars. Hovers in pairs.",
		"genome": {
			"species": "angelfish",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Pure pearl white with jet black bars - real angelfish striking look.
			"base_color": Color8(250, 250, 252),
			"accent_color": Color8(15, 15, 25),
			"adult_voxel_scale": 0.26,
			"size_potential": 1.20,
			"jaw_claw_size": 0.18,
			"max_age_s": 480.0,
			"max_speed": 0.9,
			"schooling_strength": 0.3,
			"separation_radius": 1.1,
			"herbivory": 0.4,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 3.6,
			"body_elongation": 0.85,
			"body_depth_factor": 1.75,
			"fin_length_factor": 1.65,
			"dorsal_height_factor": 1.7,
			"tail_fork_depth": 0.9,
			"pattern_type": 3,
			"pattern_coverage": 0.42,
			"pattern_density": 0.35,
			"bar_edged": true,                  # crisp jet-black vertical bars
			"swim_pattern": "hover",
			# Angelfish signature: tall arched body, lyre tail, mid-sized eyes.
			"tail_shape": 2,                    # lyre
			"eye_size_factor": 1.0,
			"back_arch": 1.45,                  # tall arched silhouette
			"ventral_profile": 1.15,
			# Angelfish-defining silhouette traits:
			#  - compressed body: tall thin disc, the unmistakable
			#    angelfish profile (extra voxels above + below midline).
			#  - matching trailing anal fin: equal length to the dorsal so
			#    the fish reads symmetrical top-to-bottom, with two long
			#    sweeping fins front-to-back like a diamond.
			#  - pointed snout: cichlid wedge face, not a blunt round
			#    cory-style head.
			"body_shape": "compressed",
			"anal_fin_length_factor": 1.7,
			"snout_pointed": true,
			"guards_clutch": true,
			# Angelfish are cichlids — territorial pair-bonders that
			# defend a small zone around their spawning site. With
			# mouthbrooding active too, breeding pairs visibly carry fry
			# in the throat before release.
			"is_territorial": true,
			"is_mouthbrooder": true,
		},
	},
	"harlequin_rasbora": {
		"label": "Harlequin rasbora",
		"description": "Tight copper-orange shoal with the signature jet-black 'pork-chop' wedge over the rear flank. Peaceful mid-water schoolers.",
		"genome": {
			"species": "harlequin_rasbora",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Warm copper-orange body with a deep black rear wedge.
			"base_color": Color8(214, 118, 96),
			"accent_color": Color8(228, 146, 110),
			"marking_color": Color8(14, 12, 16),
			"adult_voxel_scale": 0.13,
			"size_potential": 0.85,
			"jaw_claw_size": 0.03,
			"max_age_s": 230.0,
			"max_speed": 1.7,
			"schooling_strength": 1.5,
			"separation_radius": 0.5,
			"herbivory": 0.45,
			"fecundity": 0.9,
			"clutch_size": 2,
			"preferred_y": 4.0,
			"body_elongation": 0.95,
			"body_depth_factor": 1.05,           # slightly deep rasbora body
			"pattern_type": 5,                   # rear-flank black wedge
			"swim_pattern": "shoal",
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.05,
			"body_shape": "fusiform",
			"motion_gait_bias": 0.94,
			"motion_glide_bias": 0.55,
		},
	},
	"otocinclus": {
		"label": "Otocinclus (algae grazer)",
		"description": "Small armored catfish that clings to glass + broad-leaf plants and rasps algae. Schools loosely; ignored by most fish. The dedicated freshwater algae-eater the snails can't quite replace.",
		"genome": {
			"species": "otocinclus",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Pale tan-brown with a dark lateral stripe running snout-to-tail.
			"base_color": Color8(102, 118, 58),
			"accent_color": Color8(236, 232, 214),
			"marking_color": Color8(28, 32, 22),
			"eye_spot": true,
			"adult_voxel_scale": 0.12,
			"size_potential": 0.85,
			"jaw_claw_size": 0.04,
			"max_age_s": 280.0,
			"max_speed": 0.85,
			"schooling_strength": 0.85,
			"separation_radius": 0.45,
			# Strong herbivory + the algae_grazer flag drives the existing
			# fish-graze-algae path. Otos make algae a real food source
			# for fish, not just a visual problem for the player.
			"herbivory": 1.0,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 1.4,                  # bottom + glass crawler
			"body_elongation": 1.10,
			"body_depth_factor": 0.85,
			"body_shape": "fusiform",
			"ventral_profile": 0.65,             # flat glass-clinger belly
			"fin_length_factor": 0.85,
			"dorsal_height_factor": 0.7,
			"tail_fork_depth": 0.35,
			"pattern_type": 1,                   # horizontal stripe
			"metallic_scales": true,
			"swim_pattern": "shuffle",           # glass-cling crawl
			"tail_shape": 0,
			"eye_size_factor": 1.05,
			"mouth_orientation": 1,              # downturned (rasping)
			"armor_plates": true,                # scaleless catfish armor
			"algae_grazer": true,
		},
	},
	"bristlenose_pleco": {
		"label": "Bristlenose pleco (wood rasper)",
		"description": "Stout armored catfish that rasps driftwood for fiber + algae. The big chunky bottom dweller that finally makes driftwood ecologically meaningful. One per tank — they're territorial about their log.",
		"genome": {
			"species": "bristlenose_pleco",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Dark mottled brown body with paler belly + bristly snout.
			"base_color": Color8(78, 62, 48),
			"accent_color": Color8(206, 186, 148),
			"marking_color": Color8(45, 35, 28),
			"adult_voxel_scale": 0.20,
			"size_potential": 1.30,
			"jaw_claw_size": 0.10,
			"max_age_s": 540.0,
			"max_speed": 0.55,
			"schooling_strength": 0.0,
			"separation_radius": 1.4,
			"herbivory": 0.9,
			"fecundity": 0.15,
			"clutch_size": 2,
			"preferred_y": 1.0,                  # hugs the bottom + wood
			"body_elongation": 1.25,
			"body_depth_factor": 1.10,
			"body_width_factor": 1.35,
			"body_shape": "depressed",            # wide flat pleco on wood
			"dorsal_length_factor": 1.55,       # long-based dorsal spine
			"head_proportion": 1.30,
			"fin_length_factor": 1.10,
			"dorsal_height_factor": 1.45,
			"tail_fork_depth": 0.30,
			"pattern_type": 2,                   # mottled spots
			"color_dot_count": 5,
			"swim_pattern": "shuffle",
			"tail_shape": 3,                     # square paddle
			"eye_size_factor": 0.85,
			"mouth_orientation": 1,              # underslung rasping mouth
			"has_barbels": true,                 # bristle snout proxy
			"armor_plates": true,
			"algae_grazer": true,
			"is_territorial": true,              # owns the driftwood log
			# Wood-grazing mark — fish.gd reads this to bias scavenge
			# behavior toward driftwood voxels. With wood_grazer=true,
			# the bristlenose visibly hangs on the wood rasping at
			# biofilm instead of cruising the substrate.
			"wood_grazer": true,
		},
	},
	"dwarf_gourami": {
		"label": "Dwarf gourami",
		"description": "Deep-bodied labyrinth centerpiece. Flame-red flanks washed with iridescent turquoise, long pelvic feelers, and habitual surface air-gulping.",
		"genome": {
			"species": "dwarf_gourami",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			# Flame red base with a turquoise two-tone wash and red finnage.
			"base_color": Color8(198, 36, 42),
			"marking_color": Color8(28, 150, 255),
			"accent_color": Color8(24, 120, 230),
			"tail_color": Color8(210, 48, 56),
			"head_color": Color8(36, 132, 220),
			"adult_voxel_scale": 0.23,
			"size_potential": 1.25,
			"jaw_claw_size": 0.10,
			"max_age_s": 400.0,
			"max_speed": 0.95,
			"schooling_strength": 0.2,
			"separation_radius": 1.0,
			"herbivory": 0.5,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 4.4,                  # upper-mid; visits the surface
			"body_elongation": 0.8,
			"body_depth_factor": 1.6,            # deep, laterally compressed
			"fin_length_factor": 1.15,
			"dorsal_height_factor": 1.3,
			"tail_fork_depth": 0.4,
			"pattern_type": 12,                  # diagonal bars
			"pattern_type_b": 3,
			"pattern_blend": 0.45,
			"swim_pattern": "cruise",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.1,
			"back_arch": 1.3,                    # arched anabantid profile
			"ventral_profile": 1.1,
			"anal_fin_length_factor": 1.3,       # long anabantid anal fin
			# Anabantid signatures: thread-like pelvic feelers + labyrinth
			# organ for atmospheric surface breathing.
			"ventral_feelers": true,
			"labyrinth_breather": true,
			"body_shape": "compressed",
			"guards_clutch": true,
			# Dwarf gourami defend a territory around their bubble nest;
			# alpha males chase rivals out of home_radius. Mouthbrooding
			# is a creative liberty (real dwarf gourami are bubble-nest
			# builders) — the visible throat-bulge cue reads as parental
			# care, which is the gameplay we want.
			"is_territorial": true,
			"is_mouthbrooder": true,
		},
	},
	"reef_fish": {
		"label": "Mixed reef school",
		"description": "Single 'species' built to look like a mixed reef community - clownfish, tangs, chromis, anthias. Every individual rolls a unique morph at spawn.",
		"genome": {
			"species": "reef_fish",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			# Bright tropical baseline. The mixed_morphs path in fish.gd
			# init_genome OVERWRITES base_color / accent_color / pattern /
			# shape per individual so this baseline is rarely seen
			# unchanged. Strong saturation so even the random jitters
			# stay vivid.
			"base_color": Color8(245, 165, 40),       # Clownfish orange default
			"accent_color": Color8(255, 255, 255),    # crisp white bars
			"adult_voxel_scale": 0.16,
			"size_potential": 1.15,
			"jaw_claw_size": 0.20,
			"max_age_s": 260.0,
			"max_speed": 1.6,
			"schooling_strength": 0.6,                # loose - reef fish don't tight-school
			"separation_radius": 0.7,
			"herbivory": 0.5,                          # mixed reef diet
			"fecundity": 0.6,
			"clutch_size": 2,
			"preferred_y": 3.6,
			"body_elongation": 0.95,
			"body_depth_factor": 1.10,
			"fin_length_factor": 1.0,
			"swim_pattern": "shoal",
			"tail_shape": 1,
			"eye_size_factor": 1.1,
			# Mixed-morph spawn flag: each individual gets random tropical
			# colors, body_shape, pattern, tail_shape so the school reads
			# as multiple "species". See fish.gd init_genome handling.
			"mixed_morphs": true,
		},
	},
	"hillstream_loach": {
		"label": "Hillstream loach",
		"description": "Flattened torrent-dweller that clings to rock with a broad sucker belly and rasps algae film. Mottled tan over a pale underside; wide ray-like pectoral shelves.",
		"genome": {
			"species": "hillstream_loach",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			"base_color": Color8(18, 16, 14),
			"accent_color": Color8(220, 168, 36),
			"marking_color": Color8(232, 186, 64),
			"adult_voxel_scale": 0.17,
			"size_potential": 0.9,
			"max_age_s": 320.0,
			"max_speed": 1.1,
			"schooling_strength": 0.2,
			"separation_radius": 0.6,
			"herbivory": 1.0,
			"fecundity": 0.4,
			"clutch_size": 2,
			"preferred_y": 2.1,                  # hugs substrate / hardscape
			"body_elongation": 1.15,
			"body_depth_factor": 0.6,            # very flat
			"body_width_factor": 1.55,           # very wide (ray-like wings)
			"head_proportion": 1.05,
			"pattern_type": 6,                   # gold net on black
			"swim_pattern": "shuffle",
			"tail_shape": 3,                     # square paddle
			"eye_size_factor": 0.7,
			"ventral_profile": 0.7,
			"mouth_orientation": 1,              # downturned grazing mouth
			"body_shape": "depressed",
			"ventral_sucker": true,
			"algae_grazer": true,
			"wood_grazer": true,
		},
	},
	"freshwater_gar": {
		"label": "Freshwater gar",
		"description": "Long-bodied ambush predator with a needle snout. Hangs near the surface, then lunges. Olive-bronze flanks over a pale belly.",
		"genome": {
			"species": "freshwater_gar",
			"locomotion_type": "thunniform",  # CREATURE_MOTION #331
			"base_color": Color8(96, 112, 64),
			"accent_color": Color8(36, 42, 24),
			"marking_color": Color8(28, 32, 18),
			"pattern_type_b": 2,
			"pattern_blend": 0.62,
			"adult_voxel_scale": 0.2,
			"size_potential": 1.8,
			"jaw_claw_size": 0.55,
			"max_age_s": 420.0,
			"max_speed": 1.5,
			"schooling_strength": 0.0,
			"separation_radius": 1.1,
			"herbivory": 0.0,
			"fecundity": 0.3,
			"clutch_size": 2,
			"preferred_y": 4.6,                  # near the surface
			"body_elongation": 1.5,              # very long
			"body_depth_factor": 0.8,
			"body_width_factor": 0.85,
			"head_proportion": 1.1,
			"snout_length_factor": 2.2,          # signature needle beak
			"pattern_type": 1,
			"swim_pattern": "cruise",
			"tail_shape": 0,                     # forked
			"eye_size_factor": 1.0,
			"snout_pointed": true,
			"shrimp_predator": true,
			"body_shape": "sagittiform",
		},
	},
	"goby": {
		"label": "Bumblebee goby",
		"description": "Tiny bottom-percher with two distinct dorsal fins and a fused pelvic sucker it rests on leaves and rock with. Bold dark bands on gold.",
		"genome": {
			"species": "goby",
			"locomotion_type": "subcarangiform",  # CREATURE_MOTION #331
			"base_color": Color8(240, 186, 36),
			"accent_color": Color8(16, 14, 18),
			"marking_color": Color8(12, 10, 14),
			"head_proportion": 1.42,
			"dorsal_height_factor": 1.2,
			"adult_voxel_scale": 0.13,
			"size_potential": 0.7,
			"max_age_s": 280.0,
			"max_speed": 1.0,
			"schooling_strength": 0.2,
			"separation_radius": 0.6,
			"herbivory": 0.2,
			"fecundity": 0.5,
			"clutch_size": 3,
			"preferred_y": 2.2,                  # benthic perch
			"body_elongation": 1.2,
			"body_depth_factor": 0.85,
			"body_width_factor": 1.05,
			"pattern_type": 3,                   # vertical bars
			"bar_edged": true,
			"swim_pattern": "dart",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.25,
			"second_dorsal": true,
			"ventral_sucker": true,
			"body_shape": "fusiform",
		},
	},
	"severum": {
		"label": "Severum cichlid",
		"description": "Deep disc-bodied cichlid. Dominant males swell a pronounced forehead hump. Gold-green flanks broken by speckled rows; guards its fry.",
		"genome": {
			"species": "severum",
			"locomotion_type": "labriform",  # CREATURE_MOTION #331
			"base_color": Color8(168, 176, 72),
			"accent_color": Color8(48, 64, 32),
			"marking_color": Color8(210, 84, 36),
			"head_color": Color8(214, 78, 32),
			"adult_voxel_scale": 0.26,
			"size_potential": 1.9,
			"jaw_claw_size": 0.2,
			"max_age_s": 460.0,
			"max_speed": 1.1,
			"schooling_strength": 0.1,
			"separation_radius": 1.2,
			"herbivory": 0.5,
			"fecundity": 0.4,
			"clutch_size": 3,
			"preferred_y": 3.4,
			"body_elongation": 0.8,
			"body_depth_factor": 1.55,           # deep disc
			"body_width_factor": 0.85,
			"head_proportion": 1.15,
			"nuchal_hump": 0.8,                  # dominant-male forehead boss
			"pattern_type": 3,
			"pattern_intensity": 0.32,
			"pattern_type_b": 2,
			"pattern_blend": 0.28,
			"swim_pattern": "hover",
			"tail_shape": 1,                     # fan
			"eye_size_factor": 1.0,
			"back_arch": 1.3,
			"snout_pointed": true,
			"body_shape": "compressed",
			"is_territorial": true,
			"guards_clutch": true,
		},
	},
}


const SILHOUETTE_IDENTITY_KEYS: Array[String] = [
	"body_shape", "tail_shape", "pattern_type", "adipose_fin", "has_barbels",
	"armor_plates", "ventral_sucker", "second_dorsal", "ventral_feelers",
	"body_elongation", "body_depth_factor", "body_width_factor",
	"snout_length_factor", "dorsal_length_factor", "dorsal_height_factor",
	"finnage", "anal_fin_length_factor", "mixed_morphs", "mouth_orientation",
	"swim_pattern", "metallic_scales", "nuchal_hump", "wood_grazer",
	"snout_pointed", "dimorphic",
]
