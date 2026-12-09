extends RefCounted
class_name FishSpeciesData

const _FishAnatomyTable = preload("res://scripts/fish_anatomy_table.gd")

# Species → #020 family row + VISUAL_TRUTH #244 / #248 shelf corrections.

const _FAMILY_BY_SPECIES: Dictionary = {
	"glassdart": "characin", "rummy_nose": "characin", "ember_tetra": "characin",
	"neon_tetra": "characin", "black_neon": "characin", "lemon_tetra": "characin",
	"glowlight": "characin", "penguin_tetra": "characin", "congo_tetra": "characin",
	"cardinal_tetra": "characin",
	"danio": "cyprinid", "rasbora": "cyprinid", "tiger_barb": "cyprinid",
	"scissortail": "cyprinid", "harlequin_rasbora": "cyprinid",
	"chili_rasbora": "cyprinid", "galaxy_rasbora": "cyprinid", "lambchop": "cyprinid",
	"red_tail_shark": "shark_cyprinid", "rainbow_shark": "shark_cyprinid",
	"guppy": "livebearer", "molly": "livebearer", "platy": "livebearer",
	"swordtail": "livebearer", "endler": "livebearer", "mosquito_fish": "livebearer",
	"black_balloon_molly": "livebearer", "gold_balloon_molly": "livebearer",
	"sailfin_molly": "livebearer", "marble_molly": "livebearer",
	"sunset_platy": "livebearer", "black_swordtail": "livebearer",
	"killifish": "killifish", "hatchetfish": "killifish",
	"betta": "anabantoid", "halfmoon_betta": "anabantoid", "crowntail_betta": "anabantoid",
	"gourami": "anabantoid", "dwarf_gourami": "anabantoid", "honey_gourami": "anabantoid",
	"pearl_gourami": "anabantoid", "sparkling_gourami": "anabantoid",
	"paradise_fish": "anabantoid",
	"angelfish": "angel_disc", "discus": "angel_disc", "severum": "angel_disc",
	"krib": "angel_disc", "flowerhorn": "angel_disc",
	"ram": "cichlid", "apisto": "cichlid", "convict": "cichlid",
	"firemouth": "cichlid", "jewel": "cichlid", "oscar": "cichlid",
	"frontosa": "cichlid", "yellow_lab": "cichlid", "demasoni": "cichlid",
	"acei": "cichlid", "peacock": "cichlid",
	"mudsifter": "loach", "clown_loach": "loach", "yoyo_loach": "loach", "kuhli": "loach",
	"corydoras": "cory", "panda_cory": "cory", "pygmy_cory": "cory", "julii_cory": "cory",
	"pleco": "suckermouth", "bristlenose_pleco": "suckermouth", "oto": "suckermouth",
	"otocinclus": "suckermouth", "synodontis": "suckermouth", "upside_down_cat": "suckermouth",
	"hillstream_loach": "hillstream", "garra": "hillstream", "panda_garra": "hillstream",
	"siamese_algae_eater": "hillstream",
	"pufferfish": "globiform", "pea_puffer": "globiform", "figure_eight_puffer": "globiform",
	"figure_eight": "globiform",
	"bumblebee_goby": "goby", "badis": "goby", "goby": "goby", "dragon_goby": "goby",
	"freshwater_gar": "predator_longjaw", "gar": "predator_longjaw",
	"glass_cat": "ribbon_cat", "knifefish": "ribbon_cat", "ropefish": "ribbon_cat",
	"reedfish": "ribbon_cat", "snakehead": "predator_longjaw",
}

# Extra eye-line nudge (Δy, Δz) in head-local voxels — worst #248 cyclops offenders.
const _EYE_NUDGE: Dictionary = {
	"black_balloon_molly": Vector2(0.06, -0.14),
	"gold_balloon_molly": Vector2(0.06, -0.14),
	"pufferfish": Vector2(0.04, -0.06),
	"pea_puffer": Vector2(0.05, -0.05),
	"figure_eight_puffer": Vector2(0.04, -0.06),
	"honey_gourami": Vector2(0.03, -0.08),
	"halfmoon_betta": Vector2(0.02, -0.06),
	"crowntail_betta": Vector2(0.02, -0.06),
	"discus": Vector2(0.02, -0.05),
	"flowerhorn": Vector2(0.03, -0.08),
	"bristlenose_pleco": Vector2(-0.04, 0.04),
	"corydoras": Vector2(-0.03, -0.06),
	"panda_cory": Vector2(-0.03, -0.06),
	"pygmy_cory": Vector2(-0.03, -0.06),
	"glass_cat": Vector2(0.0, -0.10),
	"freshwater_gar": Vector2(0.0, -0.16),
	"mudsifter": Vector2(-0.04, -0.04),
	"clown_loach": Vector2(-0.04, -0.05),
}

# Stronger dorsal/ventral ramps when the coat would otherwise read flat (#244).
const _COUNTER_BOOST: Dictionary = {
	"black_balloon_molly": 0.16, "gold_balloon_molly": 0.16,
	"honey_gourami": 0.14, "halfmoon_betta": 0.13, "crowntail_betta": 0.13,
	"pearl_gourami": 0.12, "sparkling_gourami": 0.12,
	"lemon_tetra": 0.12, "galaxy_rasbora": 0.12,
	"glass_cat": 0.11, "chili_rasbora": 0.11,
	"sailfin_molly": 0.10, "mosquito_fish": 0.10,
	"rummy_nose": 0.12, "ember_tetra": 0.13, "betta": 0.12, "glassdart": 0.11,
}


static func family_for(species_key: String, body_shape: String = "fusiform") -> String:
	var key: String = species_key.to_lower()
	if _FAMILY_BY_SPECIES.has(key):
		return String(_FAMILY_BY_SPECIES[key])
	match body_shape:
		"compressed":
			return "angel_disc"
		"globiform":
			return "globiform"
		"anguilliform":
			return "loach"
		"depressed":
			return "cory"
		"sagittiform":
			return "predator_longjaw"
		_:
			if key.contains("tetra") or key.contains("dart"):
				return "characin"
			if key.contains("rasbora") or key.contains("danio") or key.contains("barb"):
				return "cyprinid"
			if key.contains("loach"):
				return "loach"
			if key.contains("cory"):
				return "cory"
			if key.contains("pleco") or key.contains("oto"):
				return "suckermouth"
			if key.contains("betta") or key.contains("gourami"):
				return "anabantoid"
			return "default"


static func eye_pivot(species_key: String, body_shape: String, snout_length_factor: float,
		head_proportion: float, eye_core: float, v: float, hp: float) -> Dictionary:
	var fam: String = family_for(species_key, body_shape)
	var line: Dictionary = _FishAnatomyTable.eye_line(
		fam, snout_length_factor, head_proportion, v, hp)
	var key: String = species_key.to_lower()
	if _EYE_NUDGE.has(key):
		var nudge: Vector2 = _EYE_NUDGE[key]
		line["eye_y"] = float(line["eye_y"]) + nudge.x * v * hp
		line["eye_z"] = float(line["eye_z"]) + nudge.y * v
	line["eye_x"] = float(line["eye_x"]) + eye_core * 0.18
	return line


static func counter_ramp_strength(species_key: String, matte_coat: bool) -> Dictionary:
	var dorsal: float = 0.10
	var ventral: float = 0.10
	if matte_coat:
		return {"dorsal": 0.0, "ventral": 0.0, "enabled": false}
	var key: String = species_key.to_lower()
	if _COUNTER_BOOST.has(key):
		var boost: float = float(_COUNTER_BOOST[key])
		dorsal = maxf(dorsal, boost)
		ventral = maxf(ventral, boost * 0.92)
	return {"dorsal": dorsal, "ventral": ventral, "enabled": true}