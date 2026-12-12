extends RefCounted

# Shared procedural fish genome generator for Adopt fish and Creature Creator.
# Produces coherent body_shape / swim_pattern / anatomy / color genomes that
# build through FishReferenceForm (20-24 station contoured voxel engine).

const ReferenceForm = preload("res://scripts/fish_reference_form.gd")

const BODY_SHAPES: Array[String] = [
	"fusiform", "compressed", "globiform", "anguilliform",
	"depressed", "sagittiform", "ribbon",
]
const SWIM_POOL: Array[String] = [
	"school", "shoal", "dart", "hover", "cruise", "meander", "shuffle",
]
const NAME_ADJ: Array[String] = [
	"Neon", "Crimson", "Lazuli", "Sunlit", "Twilight", "Lunar", "Ember",
	"Coral", "Frost", "Onyx", "Citrine", "Verdant", "Pearl", "Mirage",
]
const NAME_NOUN: Array[String] = [
	"Darter", "Glider", "Nibbler", "Shimmer", "Spike", "Wisp", "Crest",
	"Tang", "Sprite", "Slip", "Drake", "Veil", "Mote", "Lance",
]


static func _randf(rng: RandomNumberGenerator) -> float:
	return rng.randf() if rng != null else randf()


static func _randf_range(rng: RandomNumberGenerator, lo: float, hi: float) -> float:
	return rng.randf_range(lo, hi) if rng != null else randf_range(lo, hi)


static func _randi(rng: RandomNumberGenerator) -> int:
	return rng.randi() if rng != null else randi()


static func _randi_range(rng: RandomNumberGenerator, lo: int, hi: int) -> int:
	return rng.randi_range(lo, hi) if rng != null else randi_range(lo, hi)


static func template_options() -> Array:
	var out: Array = [["Archetype (body shape)", ""]]
	var keys: Array = ReferenceForm.PROFILES.keys()
	keys.sort()
	for k in keys:
		var ks: String = String(k)
		var label: String = ks.replace("_", " ").capitalize()
		out.append([label, ks])
	return out


static func random_genome(species_key: String = "custom_fish", rng: RandomNumberGenerator = null) -> Dictionary:
	var shape: String = BODY_SHAPES[_randi(rng) % BODY_SHAPES.size()]
	var swim: String
	var pref_y: float
	var elong: float = _randf_range(rng, 0.9, 1.2)
	var depth: float = _randf_range(rng, 0.85, 1.15)
	var width: float = _randf_range(rng, 0.85, 1.15)
	var snout: float = 1.0
	var nuchal: float = 0.0
	var sucker: bool = false
	var mouth: int = 0

	match shape:
		"depressed":
			swim = "shuffle"
			pref_y = _randf_range(rng, 1.8, 2.6)
			depth = _randf_range(rng, 0.60, 0.90)
			width = _randf_range(rng, 1.25, 1.65)
			sucker = _randf(rng) < 0.7
			mouth = 1
		"sagittiform":
			swim = "dart" if _randf(rng) < 0.65 else "cruise"
			pref_y = _randf_range(rng, 4.2, 5.3)
			elong = _randf_range(rng, 1.30, 1.58)
			snout = _randf_range(rng, 1.5, 2.3)
			mouth = -1
		"ribbon":
			swim = "meander" if _randf(rng) < 0.6 else "cruise"
			pref_y = _randf_range(rng, 2.6, 4.2)
			elong = _randf_range(rng, 1.35, 1.58)
			depth = _randf_range(rng, 0.65, 0.90)
			width = _randf_range(rng, 0.70, 0.95)
		"anguilliform":
			swim = "shuffle" if _randf(rng) < 0.5 else "meander"
			pref_y = _randf_range(rng, 1.9, 3.2)
			elong = _randf_range(rng, 1.25, 1.55)
			depth = _randf_range(rng, 0.65, 0.90)
		"compressed":
			swim = "hover" if _randf(rng) < 0.6 else "cruise"
			pref_y = _randf_range(rng, 3.0, 4.4)
			depth = _randf_range(rng, 1.30, 1.70)
			nuchal = _randf_range(rng, 0.0, 0.75) if _randf(rng) < 0.45 else 0.0
		"globiform":
			swim = "meander" if _randf(rng) < 0.55 else "hover"
			pref_y = _randf_range(rng, 2.6, 4.0)
			depth = _randf_range(rng, 1.15, 1.48)
			width = _randf_range(rng, 1.10, 1.40)
		_:  # fusiform
			swim = ["school", "shoal", "dart", "cruise"][_randi(rng) % 4]
			pref_y = _randf_range(rng, 3.4, 5.1)

	# 50% chance to adopt a curated ReferenceForm silhouette template for extra variety.
	var form_template: String = ""
	if _randf(rng) < 0.50:
		var keys: Array = ReferenceForm.PROFILES.keys()
		if not keys.is_empty():
			form_template = String(keys[_randi(rng) % keys.size()])

	var h: float = _randf(rng)
	var base_c: Color = Color.from_hsv(h, _randf_range(rng, 0.62, 1.0), _randf_range(rng, 0.70, 1.0))
	var accent_c: Color = Color.from_hsv(fposmod(h + 0.5, 1.0), _randf_range(rng, 0.65, 1.0), _randf_range(rng, 0.80, 1.0))
	var tail_hue: float = fposmod(h + (0.5 if _randf(rng) < 0.5 else 0.333), 1.0)
	var tail_c: Color = Color.from_hsv(tail_hue, _randf_range(rng, 0.78, 1.0), _randf_range(rng, 0.82, 1.0))
	var mark_c: Color = Color.from_hsv(fposmod(h + 0.15, 1.0), _randf_range(rng, 0.30, 0.90), _randf_range(rng, 0.85, 1.0))

	var display_name: String = "%s %s" % [
		NAME_ADJ[_randi(rng) % NAME_ADJ.size()],
		NAME_NOUN[_randi(rng) % NAME_NOUN.size()],
	]
	var has_barbels: bool = swim == "shuffle" or _randf(rng) < 0.22
	var armor: bool = (swim == "shuffle" and _randf(rng) < 0.45) or _randf(rng) < 0.12

	return {
		"species": species_key,
		"_display_name": display_name,
		"form_template": form_template,
		"base_color": base_c,
		"accent_color": accent_c,
		"tail_color": tail_c,
		"marking_color": mark_c,
		"adult_voxel_scale": _randf_range(rng, 0.13, 0.28),
		"max_age_s": _randf_range(rng, 180.0, 320.0),
		"max_speed": _randf_range(rng, 0.8, 2.3),
		"schooling_strength": _randf_range(rng, 0.0, 1.5),
		"separation_radius": _randf_range(rng, 0.4, 1.0),
		"herbivory": _randf_range(rng, 0.0, 1.0),
		"fecundity": _randf_range(rng, 0.4, 1.2),
		"clutch_size": _randi_range(rng, 1, 3),
		"preferred_y": pref_y,
		"swim_pattern": swim,
		"body_shape": shape,
		"body_elongation": elong,
		"body_depth_factor": depth,
		"body_width_factor": width,
		"snout_length_factor": snout,
		"snout_pointed": snout > 1.3 or _randf(rng) < 0.2,
		"nuchal_hump": nuchal,
		"ventral_sucker": sucker,
		"head_proportion": _randf_range(rng, 0.85, 1.25),
		"eye_size_factor": _randf_range(rng, 0.75, 1.45),
		"ventral_profile": _randf_range(rng, 0.75, 1.35),
		"back_arch": _randf_range(rng, 0.85, 1.35),
		"tail_shape": _randi(rng) % 6,
		"fin_length_factor": _randf_range(rng, 0.75, 1.75),
		"finnage": 1.0 if _randf(rng) < 0.6 else _randf_range(rng, 1.2, 1.9),
		"dorsal_length_factor": _randf_range(rng, 0.8, 1.1) if _randf(rng) < 0.6 else _randf_range(rng, 1.3, 2.1),
		"dorsal_height_factor": _randf_range(rng, 0.75, 1.5),
		"tail_fork_depth": _randf_range(rng, 0.5, 1.3),
		"size_potential": _randf_range(rng, 0.75, 2.2),
		"jaw_claw_size": _randf_range(rng, 0.0, 1.0),
		"pattern_type": _randi(rng) % 15,
		"color_dot_count": _randi_range(rng, 0, 3),
		"bar_edged": _randf(rng) < 0.35,
		"eye_spot": _randf(rng) < 0.28,
		"ventral_feelers": _randf(rng) < 0.20,
		"second_dorsal": _randf(rng) < 0.35,
		"has_barbels": has_barbels,
		"barbel_count": [4, 4, 6, 8][_randi(rng) % 4],
		"armor_plates": armor,
		"adipose_fin": _randf(rng) < 0.30,
		"double_tail": shape == "globiform" and _randf(rng) < 0.45,
		"dorsal_absent": shape == "globiform" and _randf(rng) < 0.25,
		"eye_sac_size": _randf_range(rng, 0.4, 1.1) if (shape == "globiform" and _randf(rng) < 0.20) else 0.0,
		"mouth_orientation": mouth,
	}
