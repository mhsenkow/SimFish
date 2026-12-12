# Playable fish people expect to see, in the same genome format as
# TankConfig.SPECIES_LIBRARY. Colour varieties share a morph palette.
# Tanks choose who appears by naming these ids in a preset stocking dict.
extends RefCounted
class_name SpeciesShelf


static func entries() -> Dictionary:
	var out: Dictionary = {}
	_add(out, "black_balloon_molly", "Black balloon molly",
		"Velvet-black round molly with a thin gold iris.",
		_livebearer(Color8(18, 16, 20), Color8(40, 38, 44), {
			"body_shape": "globiform", "body_depth_factor": 1.46,
			"body_elongation": 0.78, "fin_length_factor": 0.72,
			"dorsal_height_factor": 0.62, "pattern_type": 0, "tail_shape": 1,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.16,
		}))
	_add(out, "gold_balloon_molly", "Gold balloon molly",
		"Warm gold balloon molly with paler fins and a darker back.",
		_livebearer(Color8(232, 176, 48), Color8(140, 78, 18), {
			"body_shape": "globiform", "body_depth_factor": 1.42,
			"body_elongation": 0.8, "fin_length_factor": 0.74,
			"tail_color": Color8(255, 220, 150),
			"marking_color": Color8(120, 72, 16),
			"dorsal_height_factor": 0.66, "pattern_type": 0, "tail_shape": 1,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.16,
		}))
	_add(out, "sailfin_molly", "Sailfin molly",
		"Silver molly with a tall dotted sail and an orange edge.",
		_livebearer(Color8(186, 196, 204), Color8(255, 132, 36), {
			"body_depth_factor": 1.08, "body_elongation": 1.05,
			"dorsal_height_factor": 1.85, "finnage": 1.65,
			"fin_length_factor": 1.35, "pattern_type": 2, "color_dot_count": 4,
			"tail_shape": 1,
			"swim_pattern": "cruise", "adult_voxel_scale": 0.2,
		}))
	_add(out, "marble_molly", "Marble molly",
		"Black-and-white marbled molly. Colour rolls from the molly palette.",
		_livebearer(Color8(230, 230, 226), Color8(28, 26, 30), {
			"mixed_morphs": true, "morph_palette": "molly",
			"body_depth_factor": 1.12, "body_elongation": 1.02,
			"dorsal_height_factor": 0.95, "pattern_type": 7, "tail_shape": 1,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.18,
		}))
	_add(out, "platy", "Platy",
		"Red-orange platy with a black mark at the tail base.",
		_livebearer(Color8(220, 72, 32), Color8(14, 12, 14), {
			"mixed_morphs": true, "morph_palette": "platy",
			"body_depth_factor": 1.24, "body_elongation": 0.9,
			"dorsal_height_factor": 0.84, "pattern_type": 5, "tail_shape": 1,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.14,
		}))
	_add(out, "sunset_platy", "Sunset platy",
		"Yellow front grading to a red rear.",
		_livebearer(Color8(255, 214, 48), Color8(196, 36, 28), {
			"body_depth_factor": 1.2, "body_elongation": 0.92,
			"marking_color": Color8(188, 28, 24),
			"dorsal_height_factor": 0.88, "pattern_type": 5, "tail_shape": 1,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.14,
		}))
	_add(out, "swordtail", "Swordtail",
		"Red body, green lateral line, sword edged in black.",
		_livebearer(Color8(196, 42, 36), Color8(36, 150, 64), {
			"body_elongation": 1.28, "body_depth_factor": 0.96,
			"tail_color": Color8(16, 14, 16),
			"dorsal_height_factor": 0.78, "fin_length_factor": 1.7,
			"finnage": 1.45, "pattern_type": 10, "tail_shape": 9,
			"swim_pattern": "cruise", "adult_voxel_scale": 0.18,
			"snout_pointed": true,
		}))
	_add(out, "black_swordtail", "Black swordtail",
		"Black flank with a green sheen and a yellow sword.",
		_livebearer(Color8(16, 18, 20), Color8(36, 150, 72), {
			"body_elongation": 1.24, "body_depth_factor": 0.98,
			"tail_color": Color8(240, 204, 48),
			"metallic_scales": true,
			"dorsal_height_factor": 0.8, "fin_length_factor": 1.55,
			"pattern_type": 1, "tail_shape": 9, "swim_pattern": "cruise",
			"adult_voxel_scale": 0.18, "snout_pointed": true,
		}))
	_add(out, "mosquito_fish", "Mosquitofish",
		"Modest grey-olive livebearer with a faint scale net.",
		_livebearer(Color8(132, 128, 96), Color8(78, 74, 58), {
			"body_elongation": 1.36, "body_depth_factor": 0.7,
			"dorsal_height_factor": 0.55, "fin_length_factor": 0.7,
			"pattern_type": 6, "pattern_type_b": 8, "pattern_blend": 0.4,
			"tail_shape": 7, "swim_pattern": "shoal",
			"adult_voxel_scale": 0.09, "dimorphic": false,
		}))
	_cichlid(out, "ram", "Ram cichlid", "Gold ram with blue spangles, a red belly, and a black eye bar.",
		Color8(228, 176, 42), Color8(36, 128, 230), 0.15, 1.36, 0.91, 2, 1.15)
	_cichlid(out, "apisto", "Apistogramma", "Yellow-faced dwarf with a dark stripe and red-edged fins.",
		Color8(168, 120, 48), Color8(24, 22, 26), 0.14, 1.28, 0.94, 1, 1.45)
	_cichlid(out, "krib", "Kribensis", "Red-bellied krib. Compact and territorial.",
		Color8(140, 100, 58), Color8(22, 20, 24), 0.16, 1.32, 0.96, 1, 1.2)
	_cichlid(out, "convict", "Convict cichlid", "Black bars on a pale body. Fierce parents.",
		Color8(224, 220, 210), Color8(14, 14, 18), 0.18, 1.22, 1.0, 3, 0.9)
	_cichlid(out, "firemouth", "Firemouth cichlid", "Grey body, red throat and belly.",
		Color8(124, 136, 150), Color8(196, 36, 32), 0.2, 1.26, 1.02, 0, 1.18)
	_cichlid(out, "jewel", "Jewel cichlid", "Spangled flanks and a red belly.",
		Color8(188, 32, 36), Color8(36, 186, 176), 0.2, 1.4, 0.98, 2, 1.22)
	_cichlid(out, "oscar", "Oscar", "Dark olive oscar with orange marbling and a tail eye-spot.",
		Color8(42, 40, 28), Color8(220, 112, 28), 0.42, 1.62, 0.9, 7, 1.35)
	_cichlid(out, "discus", "Discus", "Round disc with faint bars, turquoise waves, and a red eye.",
		Color8(150, 72, 52), Color8(42, 168, 168), 0.3, 1.92, 0.82, 3, 1.48)
	_cichlid(out, "frontosa", "Frontosa", "White-blue body, broad black bars, and a blue forehead hump.",
		Color8(186, 206, 222), Color8(14, 16, 22), 0.28, 1.5, 0.95, 3, 1.28)
	out["frontosa"]["genome"]["nuchal_hump"] = 1.15
	_cichlid(out, "yellow_lab", "Yellow lab", "Solid yellow mbuna.",
		Color8(246, 210, 36), Color8(14, 14, 16), 0.16, 1.16, 1.05, 1, 0.86)
	out["yellow_lab"]["genome"]["body_shape"] = "fusiform"
	out["yellow_lab"]["genome"]["swim_pattern"] = "cruise"
	_cichlid(out, "demasoni", "Demasoni", "Blue-black barred mbuna.",
		Color8(64, 138, 220), Color8(8, 14, 32), 0.13, 1.12, 1.08, 3, 0.82)
	out["demasoni"]["genome"]["body_shape"] = "fusiform"
	_cichlid(out, "acei", "Acei", "Blue-violet body with a yellow tail.",
		Color8(72, 78, 196), Color8(240, 198, 40), 0.16, 0.94, 1.22, 0, 0.74)
	out["acei"]["genome"]["body_shape"] = "fusiform"
	out["acei"]["genome"]["schooling_strength"] = 0.8
	_cichlid(out, "peacock", "Peacock cichlid", "Blue head, yellow shoulder, barred flank, and spotted fins.",
		Color8(232, 148, 36), Color8(18, 28, 48), 0.22, 1.44, 1.0, 3, 1.3)
	out["peacock"]["genome"]["nuchal_hump"] = 0.45
	out["peacock"]["genome"]["head_color"] = Color8(28, 86, 200)
	out["peacock"]["genome"]["metallic_scales"] = true
	out["peacock"]["genome"]["pattern_type_b"] = 2
	out["peacock"]["genome"]["pattern_blend"] = 0.4
	out["ram"]["genome"]["metallic_scales"] = true
	out["ram"]["genome"]["marking_color"] = Color8(16, 16, 20)
	out["apisto"]["genome"]["head_color"] = Color8(242, 198, 48)
	out["apisto"]["genome"]["tail_color"] = Color8(186, 32, 28)
	out["apisto"]["genome"]["fin_length_factor"] = 1.35
	out["krib"]["genome"]["head_color"] = Color8(236, 190, 42)
	out["krib"]["genome"]["marking_color"] = Color8(196, 28, 40)
	out["krib"]["genome"]["pattern_type_b"] = 9
	out["krib"]["genome"]["pattern_blend"] = 0.45
	out["krib"]["genome"]["color_dot_count"] = 3
	out["convict"]["genome"]["bar_edged"] = true
	out["firemouth"]["genome"]["head_color"] = Color8(200, 32, 28)
	out["firemouth"]["genome"]["marking_color"] = Color8(14, 14, 18)
	out["jewel"]["genome"]["metallic_scales"] = true
	out["jewel"]["genome"]["color_dot_count"] = 4
	out["oscar"]["genome"]["eye_spot"] = true
	out["oscar"]["genome"]["marking_color"] = Color8(220, 120, 36)
	out["discus"]["genome"]["pattern_intensity"] = 0.28
	out["discus"]["genome"]["pattern_type_b"] = 6
	out["discus"]["genome"]["pattern_blend"] = 0.35
	out["discus"]["genome"]["metallic_scales"] = true
	out["frontosa"]["genome"]["bar_edged"] = true
	out["frontosa"]["genome"]["head_color"] = Color8(150, 176, 220)
	out["yellow_lab"]["genome"]["marking_color"] = Color8(12, 12, 14)
	out["demasoni"]["genome"]["bar_edged"] = true
	out["demasoni"]["genome"]["pattern_density"] = 0.85
	out["acei"]["genome"]["tail_color"] = Color8(242, 200, 42)
	_schooler(out, "neon_tetra", "Neon tetra", "Slim blue-and-red tetra. Smaller than the cardinal.",
		Color8(214, 218, 212), Color8(196, 32, 40), 0.16, 0.76, 1.18, 4, "school")
	out["neon_tetra"]["genome"]["marking_color"] = Color8(36, 168, 235)
	out["neon_tetra"]["genome"]["adipose_fin"] = true
	_schooler(out, "black_neon", "Black neon tetra", "A white-gold stripe on a dark body.",
		Color8(22, 24, 28), Color8(186, 228, 168), 0.17, 0.8, 1.12, 4, "school")
	out["black_neon"]["genome"]["marking_color"] = Color8(10, 10, 12)
	_schooler(out, "lemon_tetra", "Lemon tetra", "Translucent yellow tetra with a red eye.",
		Color8(236, 220, 86), Color8(16, 16, 18), 0.17, 0.9, 1.08, 0, "school")
	out["lemon_tetra"]["genome"]["tail_color"] = Color8(244, 214, 48)
	_schooler(out, "glowlight", "Glowlight tetra", "A copper stripe on a clear body.",
		Color8(214, 210, 198), Color8(228, 64, 32), 0.15, 0.74, 1.16, 1, "school")
	_schooler(out, "penguin_tetra", "Penguin tetra", "Silver tetra with a black wedge toward the tail.",
		Color8(196, 202, 206), Color8(16, 16, 20), 0.18, 0.88, 1.1, 10, "school")
	_schooler(out, "congo_tetra", "Congo tetra", "Large iridescent tetra with long fins.",
		Color8(64, 124, 186), Color8(214, 168, 48), 0.24, 1.06, 1.32, 0, "cruise")
	out["congo_tetra"]["genome"]["finnage"] = 1.55
	out["congo_tetra"]["genome"]["fin_length_factor"] = 1.45
	out["congo_tetra"]["genome"]["metallic_scales"] = true
	out["congo_tetra"]["genome"]["tail_color"] = Color8(214, 216, 208)
	out["congo_tetra"]["genome"]["tail_shape"] = 6
	_schooler(out, "chili_rasbora", "Chili rasbora", "Tiny red rasbora with a dark stripe and red-edged fins.",
		Color8(206, 32, 36), Color8(28, 16, 18), 0.08, 0.68, 1.05, 1, "shoal")
	out["chili_rasbora"]["genome"]["tail_color"] = Color8(196, 28, 32)
	_schooler(out, "galaxy_rasbora", "Galaxy rasbora", "Tiny dark body with pale spots.",
		Color8(22, 30, 72), Color8(230, 226, 210), 0.08, 0.72, 1.02, 14, "shoal")
	out["galaxy_rasbora"]["genome"]["tail_color"] = Color8(230, 118, 28)
	out["galaxy_rasbora"]["genome"]["marking_color"] = Color8(14, 14, 16)
	_schooler(out, "scissortail", "Scissortail rasbora", "Silver rasbora with a forked, marked tail.",
		Color8(196, 204, 208), Color8(28, 30, 34), 0.16, 0.84, 1.2, 0, "school")
	out["scissortail"]["genome"]["caudal_stripes"] = true
	out["scissortail"]["genome"]["tail_shape"] = 6
	_schooler(out, "lambchop", "Lambchop rasbora", "Thinner orange wedge than a harlequin, on a hotter body.",
		Color8(236, 104, 28), Color8(18, 14, 16), 0.14, 0.82, 1.06, 5, "shoal")
	out["lambchop"]["genome"]["pattern_scale"] = 0.55
	_bottom(out, "panda_cory", "Panda cory", "Pale cory with black patches.",
		Color8(226, 214, 186), Color8(16, 14, 18), 0.14, 1.12, 8)
	out["panda_cory"]["genome"]["eye_spot"] = true
	_bottom(out, "pygmy_cory", "Pygmy cory", "Tiny silver cory with one black lateral line, swimming mid-water.",
		Color8(196, 200, 204), Color8(16, 16, 20), 0.09, 0.92, 1)
	out["pygmy_cory"]["genome"]["swim_pattern"] = "shoal"
	out["pygmy_cory"]["genome"]["preferred_y"] = 3.2
	_bottom(out, "julii_cory", "Julii cory", "Fine black net of spots on the head and a line on the flank.",
		Color8(196, 176, 132), Color8(20, 18, 16), 0.15, 1.06, 6)
	out["julii_cory"]["genome"]["tail_shape"] = 8
	_bottom(out, "clown_loach", "Clown loach", "Orange loach with black bands. Needs a group.",
		Color8(228, 108, 28), Color8(14, 12, 12), 0.22, 1.32, 3)
	out["clown_loach"]["genome"]["tail_color"] = Color8(196, 32, 28)
	out["clown_loach"]["genome"]["pattern_coverage"] = 0.46
	out["clown_loach"]["genome"]["body_shape"] = "fusiform"
	out["clown_loach"]["genome"]["swim_pattern"] = "shoal"
	_bottom(out, "yoyo_loach", "Yoyo loach", "Silver loach with dark bands that read like letters.",
		Color8(198, 196, 188), Color8(28, 26, 30), 0.16, 0.9, 6)
	out["yoyo_loach"]["genome"]["body_elongation"] = 1.42
	out["yoyo_loach"]["genome"]["body_shape"] = "anguilliform"
	_bottom(out, "panda_garra", "Panda garra", "Cream and black bands with red-tinted fins and a sucker mouth.",
		Color8(226, 214, 186), Color8(16, 14, 16), 0.14, 1.0, 3)
	out["panda_garra"]["genome"]["tail_color"] = Color8(196, 48, 40)
	out["panda_garra"]["genome"]["ventral_sucker"] = true
	out["panda_garra"]["genome"]["wood_grazer"] = true
	out["panda_garra"]["genome"]["mouth_orientation"] = 1
	_center(out, "halfmoon_betta", "Halfmoon betta", "One show betta with a 180-degree tail.",
		Color8(36, 78, 190), Color8(120, 168, 235), {
			"finnage": 2.05, "fin_length_factor": 1.9, "dorsal_height_factor": 1.4,
			"tail_color": Color8(214, 228, 245), "tail_fork_depth": 0.2,
			"body_depth_factor": 1.15, "pattern_type": 0, "tail_shape": 1,
			"swim_pattern": "cruise", "is_territorial": true, "adult_voxel_scale": 0.16,
		})
	_center(out, "crowntail_betta", "Crowntail betta", "Betta with a reduced, spiky fin margin.",
		Color8(168, 28, 40), Color8(48, 14, 18), {
			"finnage": 1.55, "fin_length_factor": 1.55, "dorsal_height_factor": 1.22,
			"body_depth_factor": 1.08, "pattern_type": 0, "tail_shape": 0,
			"swim_pattern": "cruise", "is_territorial": true, "adult_voxel_scale": 0.15,
		})
	_center(out, "pearl_gourami", "Pearl gourami", "Brown-silver body with pearl dots, a black line, and an orange throat.",
		Color8(168, 156, 140), Color8(232, 224, 206), {
			"body_shape": "compressed", "body_depth_factor": 1.52,
			"marking_color": Color8(16, 16, 18), "head_color": Color8(210, 96, 36),
			"dorsal_height_factor": 1.15, "pattern_type": 2, "pattern_type_b": 1,
			"pattern_blend": 0.55, "tail_shape": 1,
			"swim_pattern": "hover", "adult_voxel_scale": 0.24, "labyrinth_breather": true,
		})
	_center(out, "honey_gourami", "Honey gourami", "Honey-gold body; males carry a dark throat and a yellow dorsal edge.",
		Color8(228, 176, 48), Color8(236, 206, 64), {
			"body_depth_factor": 1.16, "dorsal_height_factor": 0.92,
			"marking_color": Color8(242, 214, 72),
			"pattern_type": 0, "tail_shape": 1, "swim_pattern": "hover",
			"adult_voxel_scale": 0.13, "labyrinth_breather": true,
		})
	_center(out, "sparkling_gourami", "Sparkling gourami", "Tiny gourami with blue-green spangles and red-spotted fins.",
		Color8(196, 202, 188), Color8(36, 170, 150), {
			"body_depth_factor": 0.86, "body_elongation": 1.1,
			"tail_color": Color8(196, 42, 40), "color_dot_count": 3,
			"dorsal_height_factor": 0.6, "pattern_type": 2, "tail_shape": 0,
			"swim_pattern": "shoal", "adult_voxel_scale": 0.09, "labyrinth_breather": true,
		})
	_center(out, "paradise_fish", "Paradise fish", "Red and blue vertical bars with a long forked red tail.",
		Color8(186, 36, 40), Color8(28, 72, 190), {
			"body_depth_factor": 1.34, "finnage": 1.55, "dorsal_height_factor": 1.25,
			"tail_color": Color8(196, 32, 36), "bar_edged": true, "tail_shape": 0,
			"pattern_type": 3, "swim_pattern": "cruise",
			"is_territorial": true, "adult_voxel_scale": 0.2, "labyrinth_breather": true,
		})
	_center(out, "pea_puffer", "Pea puffer", "Yellow-green pea puffer with dark blotches and a pale belly.",
		Color8(176, 186, 64), Color8(28, 36, 22), {
			"body_shape": "globiform", "body_depth_factor": 1.2,
			"dorsal_height_factor": 0.58, "pattern_type": 7, "tail_shape": 1,
			"swim_pattern": "hover", "adult_voxel_scale": 0.1,
			"locomotion_type": "ostraciiform", "jaw_claw_size": 0.4,
			"is_territorial": true, "schooling_strength": 0.05,
		})
	_center(out, "figure_eight_puffer", "Figure-eight puffer", "Brackish puffer with a dark figure-eight mark.",
		Color8(36, 32, 26), Color8(228, 196, 48), {
			"body_shape": "globiform", "body_depth_factor": 1.28,
			"dorsal_height_factor": 0.64, "pattern_type": 6, "tail_shape": 1,
			"swim_pattern": "hover", "adult_voxel_scale": 0.16,
			"locomotion_type": "ostraciiform", "is_territorial": true,
		})
	_center(out, "bumblebee_goby", "Bumblebee goby", "Tiny banded goby that sits on the sand.",
		Color8(230, 200, 60), Color8(20, 18, 16), {
			"body_depth_factor": 0.9, "body_elongation": 1.05,
			"dorsal_height_factor": 0.85, "pattern_type": 3, "bar_edged": true,
			"second_dorsal": true, "tail_shape": 1,
			"swim_pattern": "shuffle", "adult_voxel_scale": 0.08,
			"ventral_sucker": true, "schooling_strength": 0.2,
		})
	_center(out, "dragon_goby", "Dragon goby", "Long violet-grey goby with gold blotches and a fin fringe.",
		Color8(88, 78, 112), Color8(212, 168, 48), {
			"body_shape": "depressed", "body_elongation": 1.85,
			"body_depth_factor": 0.7, "dorsal_height_factor": 0.45,
			"dorsal_length_factor": 1.8, "pattern_type": 7, "tail_shape": 1,
			"swim_pattern": "shuffle",
			"adult_voxel_scale": 0.26, "ventral_sucker": true,
		})
	_center(out, "reedfish", "Reedfish", "Olive snake-like body, yellow belly, and a row of small finlets.",
		Color8(96, 108, 58), Color8(228, 196, 64), {
			"body_shape": "anguilliform", "body_elongation": 2.15,
			"body_depth_factor": 0.55, "dorsal_height_factor": 0.4,
			"pattern_type": 3, "tail_shape": 0, "swim_pattern": "meander",
			"locomotion_type": "anguilliform", "adult_voxel_scale": 0.2,
		})
	_center(out, "glass_cat", "Glass catfish", "Clear, long-whiskered midwater catfish.",
		Color8(198, 208, 206), Color8(150, 156, 150), {
			"body_elongation": 1.55, "body_depth_factor": 0.62,
			"dorsal_height_factor": 0.48, "pattern_type": 1, "tail_shape": 0,
			"swim_pattern": "shoal", "has_barbels": true, "adipose_fin": true,
			"adult_voxel_scale": 0.16,
		})
	_center(out, "upside_down_cat", "Upside-down catfish", "Belly-up catfish with a dark belly, pale back, and brown mottling.",
		Color8(92, 78, 58), Color8(48, 40, 34), {
			"body_depth_factor": 1.05, "body_elongation": 1.15,
			"dorsal_height_factor": 0.85, "pattern_type": 7, "tail_shape": 0,
			"swim_pattern": "cruise", "has_barbels": true, "mouth_orientation": -1,
			"adult_voxel_scale": 0.16,
		})
	_center(out, "synodontis", "Synodontis", "Dark body with pale spots, a large adipose, and white-edged fins.",
		Color8(42, 36, 30), Color8(214, 196, 160), {
			"body_depth_factor": 1.18, "dorsal_height_factor": 1.05,
			"pattern_type": 2, "tail_shape": 0, "tail_color": Color8(230, 226, 214),
			"adipose_fin": true, "fin_length_factor": 1.35,
			"swim_pattern": "shuffle",
			"has_barbels": true, "armor_plates": true, "adult_voxel_scale": 0.2,
		})
	_center(out, "ropefish", "Ropefish", "Paler than a reedfish, with more finlets and a dark pectoral spot.",
		Color8(176, 162, 118), Color8(28, 22, 16), {
			"body_shape": "anguilliform", "body_elongation": 2.55,
			"body_depth_factor": 0.48, "dorsal_height_factor": 0.28,
			"dorsal_length_factor": 1.7,
			"pattern_type": 3, "tail_shape": 0, "swim_pattern": "meander",
			"locomotion_type": "anguilliform", "adult_voxel_scale": 0.22,
		})
	_center(out, "snakehead", "Snakehead", "Long body with chevron bands, a tail eye-spot, and a long dorsal.",
		Color8(70, 80, 55), Color8(30, 36, 24), {
			"body_elongation": 1.45, "body_depth_factor": 0.95,
			"dorsal_height_factor": 0.7, "dorsal_length_factor": 1.65,
			"pattern_type": 12, "eye_spot": true, "tail_shape": 1,
			"swim_pattern": "cruise", "snout_pointed": true,
			"is_territorial": true, "adult_voxel_scale": 0.36,
			"schooling_strength": 0.0, "max_speed": 2.2,
		})
	_center(out, "flowerhorn", "Flowerhorn", "Large forehead hump, red front, and black flower blotches.",
		Color8(196, 42, 36), Color8(214, 206, 186), {
			"body_shape": "compressed", "body_depth_factor": 1.55,
			"dorsal_height_factor": 1.2, "nuchal_hump": 1.6,
			"marking_color": Color8(16, 14, 16), "color_dot_count": 4,
			"pattern_type": 2, "tail_shape": 1, "swim_pattern": "hover",
			"is_territorial": true, "adult_voxel_scale": 0.28,
			"locomotion_type": "labriform",
		})
	_center(out, "bubble_eye_goldfish", "Bubble-eye goldfish",
		"Egg-shaped goldfish with paired eye sacs, a smooth finless back, and a divided double tail.",
		Color8(232, 126, 30), Color8(248, 184, 76), {
			"body_shape": "globiform", "body_depth_factor": 1.48,
			"body_width_factor": 1.32, "body_elongation": 0.76,
			"eye_sac_size": 1.15, "dorsal_absent": true, "double_tail": true,
			"tail_shape": 0, "fin_length_factor": 1.4, "finnage": 1.2,
			"adult_voxel_scale": 0.25, "max_speed": 0.75,
			"swim_pattern": "cruise", "dimorphism": 0.0,
			"water_type": "freshwater", "latin_name": "Carassius auratus",
		})
	_center(out, "fantail_goldfish", "Fantail goldfish",
		"Deep orange egg-shaped body, upright dorsal fin, and two spreading caudal fans.",
		Color8(238, 130, 28), Color8(255, 202, 96), {
			"body_shape": "globiform", "body_depth_factor": 1.52,
			"body_width_factor": 1.3, "body_elongation": 0.82,
			"double_tail": true, "tail_shape": 0, "fin_length_factor": 1.55,
			"finnage": 1.35, "dorsal_height_factor": 1.15,
			"adult_voxel_scale": 0.26, "max_speed": 0.9,
			"water_type": "freshwater", "latin_name": "Carassius auratus",
		})
	_center(out, "clownfish", "Ocellaris clownfish",
		"Orange reef fish with white, dark-edged vertical bars and rounded fins.",
		Color8(240, 112, 24), Color8(244, 240, 226), {
			"body_shape": "compressed", "body_depth_factor": 1.22,
			"body_elongation": 0.94, "tail_shape": 1, "pattern_type": 3,
			"bar_edged": true, "pattern_density": 0.45,
			"pattern_variation": 0.0, "pattern_scale": 0.8, "pattern_intensity": 0.9,
			"dorsal_length_factor": 1.6, "fin_length_factor": 0.8,
			"adult_voxel_scale": 0.19, "swim_pattern": "hover",
			"water_type": "saltwater", "latin_name": "Amphiprion ocellaris",
		})
	_center(out, "yellow_tang", "Yellow tang",
		"Lemon-yellow compressed disc, extended snout, tall dorsal and anal fins.",
		Color8(244, 216, 28), Color8(248, 228, 72), {
			"body_shape": "compressed", "body_depth_factor": 1.72,
			"body_elongation": 0.86, "body_width_factor": 0.65,
			"snout_length_factor": 1.65, "snout_pointed": true,
			"dorsal_height_factor": 1.65, "anal_fin_length_factor": 1.4,
			"tail_shape": 3, "adult_voxel_scale": 0.24,
			"swim_pattern": "cruise", "herbivory": 0.9,
			"water_type": "saltwater", "latin_name": "Zebrasoma flavescens",
		})
	# --- Hobby best-sellers (Aquatic Arts / LiveAquaria / Aquarium Co-Op) ---
	_schooler(out, "cardinal_tetra", "Cardinal tetra",
		"Electric-blue lateral bar over a full-length crimson belly; luminous Amazon shoaler.",
		Color8(224, 36, 48), Color8(24, 178, 248), 0.145, 0.92, 1.10, 1, "school")
	out["cardinal_tetra"]["genome"]["latin_name"] = "Paracheirodon axelrodi"
	_schooler(out, "cherry_barb", "Cherry barb",
		"Ruby-crimson peaceful barb with a dark lateral stripe; glows against green stems.",
		Color8(204, 42, 46), Color8(48, 22, 24), 0.16, 1.02, 1.08, 1, "shoal")
	out["cherry_barb"]["genome"]["latin_name"] = "Puntius titteya"
	_schooler(out, "tiger_barb", "Tiger barb",
		"Golden-amber diamond body banded with four crisp black vertical bars and red-tipped fins.",
		Color8(232, 178, 74), Color8(24, 26, 30), 0.19, 1.48, 0.92, 3, "school")
	out["tiger_barb"]["genome"]["latin_name"] = "Puntigrus tetrazona"
	_schooler(out, "white_cloud", "White cloud minnow",
		"Cool-water silver-bronze minnow with a golden lateral glint and crimson-rimmed tail.",
		Color8(178, 184, 166), Color8(216, 62, 54), 0.145, 0.88, 1.18, 1, "school")
	out["white_cloud"]["genome"]["latin_name"] = "Tanichthys albonubes"
	_schooler(out, "boesemani_rainbow", "Boesemani rainbowfish",
		"Iridescent slate-blue forebody transitioning sharply into a blazing sunset-orange tail half.",
		Color8(68, 134, 196), Color8(242, 128, 34), 0.21, 1.32, 1.06, 2, "school")
	out["boesemani_rainbow"]["genome"]["latin_name"] = "Melanotaenia boesemani"
	_bottom(out, "sterbai_cory", "Sterba's cory",
		"Dark chocolate armored corydoras speckled in white pearls with bright orange pectoral spines.",
		Color8(72, 62, 56), Color8(236, 132, 42), 0.18, 1.14, 4)
	out["sterbai_cory"]["genome"]["latin_name"] = "Corydoras sterbai"
	_center(out, "kuhli_loach", "Kuhli loach",
		"Noodle-bodied nocturnal loach ringed in warm cinnamon-orange and dark espresso bands.",
		Color8(226, 138, 68), Color8(36, 28, 26), {
			"body_shape": "anguilliform", "locomotion_type": "anguilliform",
			"body_depth_factor": 0.56, "body_elongation": 1.62,
			"pattern_type": 3, "tail_shape": 1, "has_barbels": true,
			"preferred_y": 1.0, "adult_voxel_scale": 0.17,
			"swim_pattern": "shuffle", "latin_name": "Pangio kuhlii",
		})
	_schooler(out, "silver_dollar", "Silver dollar",
		"Mirror-silver disc-bodied herbivore that glides in tight, glinting midwater shoals.",
		Color8(206, 214, 222), Color8(232, 182, 154), 0.24, 1.68, 0.88, 0, "school")
	out["silver_dollar"]["genome"]["herbivory"] = 0.95
	out["silver_dollar"]["genome"]["latin_name"] = "Metynnis argenteus"
	_center(out, "marble_hatchetfish", "Marble hatchetfish",
		"Deep-keeled surface swimmer marbled in dark sepia and silver; hugs floating roots.",
		Color8(204, 198, 182), Color8(56, 44, 34), {
			"body_shape": "compressed", "body_depth_factor": 1.56,
			"body_elongation": 0.92, "preferred_y": 5.3,
			"mouth_orientation": -1, "schooling_strength": 1.35,
			"adult_voxel_scale": 0.15, "swim_pattern": "school",
			"pattern_type": 2, "latin_name": "Carnegiella strigata",
		})
	_center(out, "black_ghost_knifefish", "Black ghost knifefish",
		"Velvet-black nocturnal oddball propelled by a rippling ventral ribbon fin, ringed in white at the tail.",
		Color8(20, 22, 26), Color8(236, 236, 240), {
			"body_shape": "compressed", "locomotion_type": "gymnotiform",
			"body_depth_factor": 1.02, "body_elongation": 1.52,
			"anal_fin_length_factor": 2.2, "tail_shape": 1,
			"adult_voxel_scale": 0.24, "swim_pattern": "hover",
			"schooling_strength": 0.1, "latin_name": "Apteronotus albifrons",
		})
	# --- Saltwater Reef Best-Sellers (LiveAquaria) ---
	_center(out, "blue_hippo_tang", "Blue hippo tang",
		"Electric royal-blue reef surgeonfish stamped with a black painter's palette and canary-yellow tail.",
		Color8(28, 96, 224), Color8(246, 214, 34), {
			"body_shape": "compressed", "body_depth_factor": 1.56,
			"body_elongation": 0.94, "body_width_factor": 0.68,
			"dorsal_height_factor": 1.35, "tail_shape": 3,
			"adult_voxel_scale": 0.25, "swim_pattern": "cruise",
			"herbivory": 0.85, "water_type": "saltwater",
			"latin_name": "Paracanthurus hepatus",
		})
	_center(out, "royal_gramma", "Royal gramma",
		"Bicolor reef basslet dipped half in vivid magenta-violet and half in luminous golden yellow.",
		Color8(178, 36, 168), Color8(246, 206, 36), {
			"body_shape": "fusiform", "body_depth_factor": 1.02,
			"body_elongation": 1.10, "pattern_type": 2,
			"adult_voxel_scale": 0.17, "swim_pattern": "hover",
			"water_type": "saltwater", "latin_name": "Gramma loreto",
		})
	_center(out, "firefish_goby", "Red firefish",
		"Ivory-white reef dartfish flushing into fiery crimson toward the tail, crowned with a tall pennant dorsal spine.",
		Color8(244, 240, 232), Color8(232, 66, 34), {
			"body_shape": "fusiform", "body_depth_factor": 0.82,
			"body_elongation": 1.24, "dorsal_height_factor": 2.1,
			"adult_voxel_scale": 0.165, "swim_pattern": "dart",
			"preferred_y": 3.6, "water_type": "saltwater",
			"latin_name": "Nemateleotris magnifica",
		})
	_center(out, "pajama_cardinal", "Pajama cardinalfish",
		"Peaceful reef hoverer with a chartreuse face, bold black waist band, and orange polka-dotted rear.",
		Color8(196, 212, 118), Color8(224, 92, 36), {
			"body_shape": "compressed", "body_depth_factor": 1.38,
			"body_elongation": 0.94, "pattern_type": 3,
			"dorsal_height_factor": 1.55, "adult_voxel_scale": 0.18,
			"swim_pattern": "hover", "schooling_strength": 0.9,
			"water_type": "saltwater", "latin_name": "Sphaeramia nematoptera",
		})
	_schooler(out, "green_chromis", "Green reef chromis",
		"Iridescent seafoam-mint damselfish that shimmers in open, peaceful reef shoals.",
		Color8(92, 206, 188), Color8(168, 240, 226), 0.16, 1.22, 0.96, 0, "school")
	out["green_chromis"]["genome"]["water_type"] = "saltwater"
	out["green_chromis"]["genome"]["latin_name"] = "Chromis viridis"
	_center(out, "mandarin_dragonet", "Green mandarin",
		"Psychedelic reef dragonet swirled in emerald, electric sapphire, and tangerine ribbons.",
		Color8(46, 168, 128), Color8(244, 118, 28), {
			"body_shape": "depressed", "body_depth_factor": 0.86,
			"body_elongation": 1.12, "dorsal_height_factor": 1.65,
			"pattern_type": 4, "preferred_y": 1.5,
			"adult_voxel_scale": 0.175, "swim_pattern": "hover",
			"water_type": "saltwater", "latin_name": "Synchiropus splendidus",
		})
	_center(out, "coral_beauty", "Coral beauty angelfish",
		"Dwarf reef angelfish dressed in deep indigo-violet flanks lit from within by a glowing tangerine core.",
		Color8(48, 42, 146), Color8(242, 116, 36), {
			"body_shape": "compressed", "body_depth_factor": 1.58,
			"body_elongation": 0.92, "dorsal_height_factor": 1.45,
			"pattern_type": 3, "tail_shape": 1,
			"adult_voxel_scale": 0.21, "swim_pattern": "cruise",
			"water_type": "saltwater", "latin_name": "Centropyge bispinosa",
		})
	_center(out, "watchman_goby", "Yellow watchman goby",
		"Sunny lemon-yellow sand-bed sentinel dusted with pale blue pearls; perches outside coral burrows.",
		Color8(244, 208, 56), Color8(136, 204, 240), {
			"body_shape": "fusiform", "body_depth_factor": 0.88,
			"body_elongation": 1.22, "preferred_y": 1.1,
			"pattern_type": 4, "adult_voxel_scale": 0.175,
			"swim_pattern": "shuffle", "water_type": "saltwater",
			"latin_name": "Cryptocentrus cinctus",
		})
	_center(out, "red_tail_shark", "Red-tail shark",
		"Sleek velvet-black bottom cruiser with a blazing crimson-red forked tail; patrols driftwood caves.",
		Color8(20, 22, 26), Color8(232, 42, 34), {
			"body_shape": "fusiform", "body_depth_factor": 0.96,
			"body_elongation": 1.28, "dorsal_height_factor": 1.35,
			"tail_shape": 0, "preferred_y": 1.6, "has_barbels": true,
			"adult_voxel_scale": 0.22, "swim_pattern": "cruise",
			"is_territorial": true, "latin_name": "Epalzeorhynchos bicolor",
		})
	_center(out, "peacock_gudgeon", "Peacock gudgeon",
		"Iridescent blue-silver dwarf gudgeon painted in cherry-red bars and golden-edged peacock fins.",
		Color8(116, 178, 224), Color8(226, 62, 58), {
			"body_shape": "fusiform", "body_depth_factor": 0.96,
			"body_elongation": 1.14, "pattern_type": 3,
			"preferred_y": 2.4, "adult_voxel_scale": 0.16,
			"swim_pattern": "hover", "latin_name": "Tateurndina ocellicauda",
		})
	# Photo-reference coats remain genome colors, so inheritance still works.
	out["oscar"]["genome"]["base_color"] = Color8(29, 33, 28)
	out["oscar"]["genome"]["accent_color"] = Color8(216, 79, 24)
	out["neon_tetra"]["genome"]["base_color"] = Color8(122, 144, 132)
	out["neon_tetra"]["genome"]["marking_color"] = Color8(22, 170, 244)
	out["black_balloon_molly"]["genome"]["base_color"] = Color8(12, 17, 20)
	out["yellow_tang"]["genome"]["base_color"] = Color8(233, 240, 16)
	# Preserve named varieties: never roll the mixed reef/molly palette here.
	out["black_balloon_molly"]["genome"]["dimorphism"] = 0.15
	out["black_balloon_molly"]["genome"]["female_color"] = Color8(12, 17, 20)
	out["oscar"]["genome"]["dorsal_length_factor"] = 1.8
	out["oscar"]["genome"]["head_proportion"] = 1.2
	return out


# The two colours a species must still read as when it is only about twelve
# pixels tall. The distance pass keeps these and drops the rest of the coat.
static func signature_colors(species_id: String) -> Array:
	var genome: Dictionary = {}
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var cfg: Node = AppServices.tank_config()
		if cfg != null:
			var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
			if lib.has(species_id):
				genome = lib[species_id].get("genome", {})
	if genome.is_empty() and entries().has(species_id):
		genome = entries()[species_id].get("genome", {})
	var base: Color = genome.get("base_color", Color(0.45, 0.52, 0.48))
	var accent: Color = genome.get("accent_color", base.darkened(0.28))
	return [base, accent]


static func _add(out: Dictionary, id: String, label: String, desc: String, genome: Dictionary) -> void:
	genome["species"] = id
	genome["hue_variation"] = 0.01
	out[id] = {"label": label, "description": desc, "genome": genome}


static func _base(base: Color, accent: Color) -> Dictionary:
	return {
		"locomotion_type": "subcarangiform",
		"base_color": base, "accent_color": accent,
		"adult_voxel_scale": 0.16, "max_speed": 1.4, "max_age_s": 240.0,
		"schooling_strength": 0.45, "separation_radius": 0.6,
		"herbivory": 0.5, "fecundity": 0.6, "clutch_size": 2,
		"preferred_y": 3.4, "body_elongation": 1.0, "body_depth_factor": 1.0,
		"body_shape": "fusiform", "swim_pattern": "shoal",
		"pattern_type": 0, "tail_shape": 0, "eye_size_factor": 1.0,
	}


static func _livebearer(base: Color, accent: Color, over: Dictionary) -> Dictionary:
	var g: Dictionary = _base(base, accent)
	g["is_livebearer"] = true
	g["dimorphic"] = true
	g["fecundity"] = 1.4
	g["clutch_size"] = 4
	g["herbivory"] = 0.7
	g.merge(over, true)
	return g


static func _cichlid(out: Dictionary, id: String, label: String, desc: String,
		base: Color, accent: Color, scale: float, depth: float, elong: float,
		pattern: int, dorsal: float) -> void:
	var g: Dictionary = _base(base, accent)
	g.merge({
		"locomotion_type": "labriform",
		"body_shape": "compressed",
		"body_depth_factor": depth,
		"body_elongation": elong,
		"dorsal_height_factor": dorsal,
		"pattern_type": pattern,
		"tail_shape": 1,
		"swim_pattern": "hover",
		"adult_voxel_scale": scale,
		"schooling_strength": 0.15,
		"is_territorial": true,
		"guards_clutch": true,
		"max_speed": 1.05,
	}, true)
	_add(out, id, label, desc, g)


static func _schooler(out: Dictionary, id: String, label: String, desc: String,
		base: Color, accent: Color, scale: float, depth: float, elong: float,
		pattern: int, swim: String) -> void:
	var g: Dictionary = _base(base, accent)
	g.merge({
		"body_depth_factor": depth,
		"body_elongation": elong,
		"dorsal_height_factor": 0.7 + depth * 0.15,
		"pattern_type": pattern,
		"tail_shape": 0,
		"swim_pattern": swim,
		"adult_voxel_scale": scale,
		"schooling_strength": 1.4,
		"adipose_fin": true,
		"max_speed": 1.8,
		"preferred_y": 4.0,
	}, true)
	_add(out, id, label, desc, g)


static func _bottom(out: Dictionary, id: String, label: String, desc: String,
		base: Color, accent: Color, scale: float, depth: float, pattern: int) -> void:
	var g: Dictionary = _base(base, accent)
	g.merge({
		"body_depth_factor": depth,
		"dorsal_height_factor": 0.65,
		"pattern_type": pattern,
		"tail_shape": 1,
		"swim_pattern": "shuffle",
		"adult_voxel_scale": scale,
		"schooling_strength": 0.55,
		"has_barbels": true,
		"armor_plates": true,
		"preferred_y": 1.2,
		"mouth_orientation": 1,
		"herbivory": 0.9,
		"max_speed": 1.0,
	}, true)
	_add(out, id, label, desc, g)


static func _center(out: Dictionary, id: String, label: String, desc: String,
		base: Color, accent: Color, over: Dictionary) -> void:
	var g: Dictionary = _base(base, accent)
	g.merge(over, true)
	_add(out, id, label, desc, g)
