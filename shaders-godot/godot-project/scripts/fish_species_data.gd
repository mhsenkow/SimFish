extends RefCounted
class_name FishSpeciesData

const _FishAnatomyTable = preload("res://scripts/fish_anatomy_table.gd")

# Species → #020 family row + VISUAL_TRUTH #244 / #248 shelf corrections.

const _FAMILY_BY_SPECIES: Dictionary = {
	"glassdart": "characin", "rummy_nose": "characin", "ember_tetra": "characin",
	"neon_tetra": "characin", "black_neon": "characin", "lemon_tetra": "characin",
	"glowlight": "characin", "penguin_tetra": "characin", "congo_tetra": "characin",
	"cardinal_tetra": "characin", "danio": "cyprinid", "tiger_barb": "cyprinid",
	"scissortail": "cyprinid", "harlequin_rasbora": "cyprinid", "chili_rasbora": "cyprinid",
	"galaxy_rasbora": "cyprinid", "lambchop": "cyprinid", "red_tail_shark": "shark_cyprinid",
	"guppy": "livebearer", "platy": "livebearer", "swordtail": "livebearer",
	"endler": "livebearer", "mosquito_fish": "livebearer", "black_balloon_molly": "livebearer",
	"gold_balloon_molly": "livebearer", "sailfin_molly": "livebearer", "marble_molly": "livebearer",
	"sunset_platy": "livebearer", "black_swordtail": "livebearer", "killifish": "killifish",
	"betta": "anabantoid", "halfmoon_betta": "anabantoid", "crowntail_betta": "anabantoid",
	"dwarf_gourami": "anabantoid", "honey_gourami": "anabantoid", "pearl_gourami": "anabantoid",
	"sparkling_gourami": "anabantoid", "paradise_fish": "anabantoid", "angelfish": "angel_disc",
	"discus": "angel_disc", "severum": "angel_disc", "krib": "angel_disc",
	"flowerhorn": "angel_disc", "ram": "cichlid", "apisto": "cichlid",
	"convict": "cichlid", "firemouth": "cichlid", "jewel": "cichlid",
	"oscar": "cichlid", "frontosa": "cichlid", "yellow_lab": "cichlid",
	"demasoni": "cichlid", "acei": "cichlid", "peacock": "cichlid",
	"mudsifter": "loach", "clown_loach": "loach", "yoyo_loach": "loach",
	"corydoras": "cory", "panda_cory": "cory", "pygmy_cory": "cory",
	"julii_cory": "cory", "bristlenose_pleco": "suckermouth", "otocinclus": "suckermouth",
	"synodontis": "suckermouth", "upside_down_cat": "suckermouth", "hillstream_loach": "hillstream",
	"panda_garra": "hillstream", "pufferfish": "globiform", "pea_puffer": "globiform",
	"figure_eight_puffer": "globiform", "bumblebee_goby": "goby", "goby": "goby",
	"dragon_goby": "goby", "freshwater_gar": "predator_longjaw", "glass_cat": "ribbon_cat",
	"black_ghost_knifefish": "ribbon_cat", "ropefish": "ribbon_cat", "reedfish": "ribbon_cat",
	"snakehead": "predator_longjaw", "cherry_barb": "cyprinid", "white_cloud": "cyprinid",
	"boesemani_rainbow": "cyprinid", "fantail_goldfish": "cyprinid", "bubble_eye_goldfish": "cyprinid",
	"sterbai_cory": "cory", "kuhli_loach": "loach", "silver_dollar": "angel_disc",
	"marble_hatchetfish": "killifish", "peacock_gudgeon": "goby", "clownfish": "reef_damsel",
	"yellow_tang": "reef_tang", "blue_hippo_tang": "reef_tang", "coral_beauty": "reef_tang",
	"pajama_cardinal": "reef_damsel", "royal_gramma": "reef_damsel", "green_chromis": "reef_damsel",
	"firefish_goby": "goby", "watchman_goby": "goby", "mandarin_dragonet": "goby",
	"reef_fish": "reef_damsel",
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
	var key: String = SpeciesCatalog.canonical_key(species_key)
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
		"ribbon":
			return "ribbon_cat"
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


# Biologically coherent body-plan clade for breeding inheritance. Keeps a
# loach lineage anguilliform/ribbon, a puffer globiform, a flatfish depressed,
# etc., instead of jumping across incompatible body plans in a single generation.
static func allowed_shapes_for_clade(species_key: String, current_shape: String = "fusiform") -> Array[String]:
	var fam: String = family_for(species_key, current_shape)
	match fam:
		"loach", "ribbon_cat":
			return ["anguilliform", "ribbon"]
		"globiform":
			return ["globiform"]
		"cory", "suckermouth", "hillstream":
			return ["depressed", "fusiform"]
		"angel_disc", "reef_tang":
			return ["compressed"]
		"predator_longjaw":
			return ["sagittiform", "fusiform"]
		"cichlid", "anabantoid", "reef_damsel":
			return ["compressed", "fusiform"]
		"goby":
			return ["fusiform", "depressed"]
		"characin", "cyprinid", "livebearer", "killifish", "shark_cyprinid":
			return ["fusiform", "sagittiform"]
		_:
			return [current_shape] if current_shape != "" else ["fusiform"]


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


# Canonical biological & care metadata for all 100 playable fish species.
# Keys: latin, water (freshwater|saltwater|brackish), temp (°C), ph, diet, origin.
const FIELD_GUIDE: Dictionary = {
	"acei": {"latin": "Pseudotropheus acei", "water": "freshwater", "temp": "24–28 °C", "ph": "7.8–8.6", "diet": "Herbivore", "origin": "Lake Malawi"},
	"angelfish": {"latin": "Pterophyllum scalare", "water": "freshwater", "temp": "24–28 °C", "ph": "6.0–7.4", "diet": "Omnivore", "origin": "Amazon Basin"},
	"apisto": {"latin": "Apistogramma cacatuoides", "water": "freshwater", "temp": "24–27 °C", "ph": "6.0–7.2", "diet": "Micro-predator", "origin": "Amazon Basin"},
	"betta": {"latin": "Betta splendens", "water": "freshwater", "temp": "25–28 °C", "ph": "6.5–7.5", "diet": "Carnivore", "origin": "Southeast Asia"},
	"black_balloon_molly": {"latin": "Poecilia sphenops", "water": "brackish", "temp": "24–28 °C", "ph": "7.5–8.4", "diet": "Omnivore", "origin": "Central America"},
	"black_ghost_knifefish": {"latin": "Apteronotus albifrons", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.5", "diet": "Carnivore", "origin": "Amazon Basin"},
	"black_neon": {"latin": "Hyphessobrycon herbertaxelrodi", "water": "freshwater", "temp": "22–26 °C", "ph": "5.5–7.5", "diet": "Omnivore", "origin": "Paraguay Basin"},
	"black_swordtail": {"latin": "Xiphophorus hellerii", "water": "freshwater", "temp": "22–26 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Central America"},
	"blue_hippo_tang": {"latin": "Paracanthurus hepatus", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Herbivore", "origin": "Indo-Pacific Reef"},
	"boesemani_rainbow": {"latin": "Melanotaenia boesemani", "water": "freshwater", "temp": "25–28 °C", "ph": "7.0–8.0", "diet": "Omnivore", "origin": "West Papua"},
	"bristlenose_pleco": {"latin": "Ancistrus cirrhosus", "water": "freshwater", "temp": "22–27 °C", "ph": "6.5–7.6", "diet": "Algae grazer", "origin": "South America"},
	"bubble_eye_goldfish": {"latin": "Carassius auratus", "water": "freshwater", "temp": "18–22 °C", "ph": "7.0–7.8", "diet": "Omnivore", "origin": "East Asia"},
	"bumblebee_goby": {"latin": "Brachygobius doriae", "water": "brackish", "temp": "24–28 °C", "ph": "7.5–8.4", "diet": "Micro-predator", "origin": "Southeast Asia"},
	"cardinal_tetra": {"latin": "Paracheirodon axelrodi", "water": "freshwater", "temp": "23–27 °C", "ph": "5.0–7.0", "diet": "Omnivore", "origin": "Rio Negro / Orinoco"},
	"cherry_barb": {"latin": "Puntius titteya", "water": "freshwater", "temp": "22–27 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "Sri Lanka"},
	"chili_rasbora": {"latin": "Boraras brigittae", "water": "freshwater", "temp": "24–28 °C", "ph": "5.0–7.0", "diet": "Micro-predator", "origin": "Borneo"},
	"clown_loach": {"latin": "Chromobotia macracanthus", "water": "freshwater", "temp": "25–30 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "Sumatra / Borneo"},
	"clownfish": {"latin": "Amphiprion ocellaris", "water": "saltwater", "temp": "24–27 °C", "ph": "8.0–8.4", "diet": "Omnivore", "origin": "Indo-Pacific Reef"},
	"congo_tetra": {"latin": "Phenacogrammus interruptus", "water": "freshwater", "temp": "23–27 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "Congo Basin"},
	"convict": {"latin": "Amatitlania nigrofasciata", "water": "freshwater", "temp": "22–28 °C", "ph": "6.8–8.0", "diet": "Omnivore", "origin": "Central America"},
	"coral_beauty": {"latin": "Centropyge bispinosa", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Omnivore", "origin": "Indo-Pacific Reef"},
	"corydoras": {"latin": "Corydoras aeneus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.2–7.6", "diet": "Omnivore", "origin": "South America"},
	"crowntail_betta": {"latin": "Betta splendens", "water": "freshwater", "temp": "25–28 °C", "ph": "6.5–7.5", "diet": "Carnivore", "origin": "Southeast Asia"},
	"danio": {"latin": "Danio rerio", "water": "freshwater", "temp": "18–24 °C", "ph": "6.5–7.8", "diet": "Omnivore", "origin": "South Asia"},
	"demasoni": {"latin": "Chindongo demasoni", "water": "freshwater", "temp": "24–28 °C", "ph": "7.8–8.6", "diet": "Herbivore", "origin": "Lake Malawi"},
	"discus": {"latin": "Symphysodon aequifasciatus", "water": "freshwater", "temp": "28–30 °C", "ph": "5.5–6.8", "diet": "Omnivore", "origin": "Amazon Basin"},
	"dragon_goby": {"latin": "Gobioides broussonnetii", "water": "brackish", "temp": "22–27 °C", "ph": "7.5–8.4", "diet": "Omnivore", "origin": "Atlantic Estuaries"},
	"dwarf_gourami": {"latin": "Trichogaster lalius", "water": "freshwater", "temp": "24–28 °C", "ph": "6.5–7.5", "diet": "Omnivore", "origin": "South Asia"},
	"ember_tetra": {"latin": "Hyphessobrycon amandae", "water": "freshwater", "temp": "24–28 °C", "ph": "5.8–7.0", "diet": "Micro-predator", "origin": "Araguaia Basin"},
	"endler": {"latin": "Poecilia wingei", "water": "freshwater", "temp": "24–28 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Venezuela"},
	"fantail_goldfish": {"latin": "Carassius auratus", "water": "freshwater", "temp": "18–23 °C", "ph": "7.0–8.0", "diet": "Omnivore", "origin": "East Asia"},
	"figure_eight_puffer": {"latin": "Dichotomyctere ocellatus", "water": "brackish", "temp": "24–28 °C", "ph": "7.6–8.4", "diet": "Invertivore", "origin": "Southeast Asia"},
	"firefish_goby": {"latin": "Nemateleotris magnifica", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Carnivore", "origin": "Indo-Pacific Reef"},
	"firemouth": {"latin": "Thorichthys meeki", "water": "freshwater", "temp": "24–28 °C", "ph": "6.8–8.0", "diet": "Omnivore", "origin": "Central America"},
	"flowerhorn": {"latin": "Amphilophus hybrid", "water": "freshwater", "temp": "27–30 °C", "ph": "7.2–8.0", "diet": "Carnivore", "origin": "Captive Hybrid"},
	"freshwater_gar": {"latin": "Xenentodon cancila", "water": "freshwater", "temp": "22–28 °C", "ph": "6.5–7.5", "diet": "Carnivore", "origin": "South Asia"},
	"frontosa": {"latin": "Cyphotilapia frontosa", "water": "freshwater", "temp": "24–27 °C", "ph": "8.0–9.0", "diet": "Carnivore", "origin": "Lake Tanganyika"},
	"galaxy_rasbora": {"latin": "Danio margaritatus", "water": "freshwater", "temp": "20–24 °C", "ph": "6.8–7.8", "diet": "Micro-predator", "origin": "Myanmar"},
	"glass_cat": {"latin": "Kryptopterus vitreolus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.5–7.4", "diet": "Micro-predator", "origin": "Thailand"},
	"glassdart": {"latin": "Paracheirodon simulans", "water": "freshwater", "temp": "23–27 °C", "ph": "5.5–7.0", "diet": "Omnivore", "origin": "Amazon Basin"},
	"glowlight": {"latin": "Hemigrammus erythrozonus", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "Guyana"},
	"goby": {"latin": "Stiphodon percnopterygionus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.8–7.8", "diet": "Algae grazer", "origin": "Indo-Pacific Streams"},
	"gold_balloon_molly": {"latin": "Poecilia sphenops", "water": "brackish", "temp": "24–28 °C", "ph": "7.5–8.4", "diet": "Omnivore", "origin": "Central America"},
	"green_chromis": {"latin": "Chromis viridis", "water": "saltwater", "temp": "24–27 °C", "ph": "8.1–8.4", "diet": "Omnivore", "origin": "Indo-Pacific Reef"},
	"guppy": {"latin": "Poecilia reticulata", "water": "freshwater", "temp": "22–27 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Northern South America"},
	"halfmoon_betta": {"latin": "Betta splendens", "water": "freshwater", "temp": "25–28 °C", "ph": "6.5–7.5", "diet": "Carnivore", "origin": "Southeast Asia"},
	"harlequin_rasbora": {"latin": "Trigonostigma heteromorpha", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "Southeast Asia"},
	"hillstream_loach": {"latin": "Sewellia lineolata", "water": "freshwater", "temp": "18–23 °C", "ph": "6.8–7.8", "diet": "Algae grazer", "origin": "Vietnam"},
	"honey_gourami": {"latin": "Trichogaster chuna", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.5", "diet": "Omnivore", "origin": "India / Bangladesh"},
	"jewel": {"latin": "Hemichromis bimaculatus", "water": "freshwater", "temp": "24–28 °C", "ph": "6.5–7.8", "diet": "Carnivore", "origin": "West Africa"},
	"julii_cory": {"latin": "Corydoras trilineatus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.2–7.6", "diet": "Omnivore", "origin": "Amazon Basin"},
	"killifish": {"latin": "Aphyosemion australe", "water": "freshwater", "temp": "21–24 °C", "ph": "6.0–7.0", "diet": "Micro-predator", "origin": "West Africa"},
	"krib": {"latin": "Pelvicachromis pulcher", "water": "freshwater", "temp": "24–27 °C", "ph": "6.2–7.6", "diet": "Omnivore", "origin": "Nigeria / Cameroon"},
	"kuhli_loach": {"latin": "Pangio kuhlii", "water": "freshwater", "temp": "24–28 °C", "ph": "5.5–7.0", "diet": "Omnivore", "origin": "Southeast Asia"},
	"lambchop": {"latin": "Trigonostigma espei", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.2", "diet": "Omnivore", "origin": "Thailand / Cambodia"},
	"lemon_tetra": {"latin": "Hyphessobrycon pulchripinnis", "water": "freshwater", "temp": "23–28 °C", "ph": "6.0–7.6", "diet": "Omnivore", "origin": "Tapajos Basin"},
	"mandarin_dragonet": {"latin": "Synchiropus splendidus", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Micro-predator", "origin": "Western Pacific Reef"},
	"marble_hatchetfish": {"latin": "Carnegiella strigata", "water": "freshwater", "temp": "24–28 °C", "ph": "5.5–7.0", "diet": "Micro-predator", "origin": "Amazon Basin"},
	"marble_molly": {"latin": "Poecilia sphenops", "water": "brackish", "temp": "24–28 °C", "ph": "7.5–8.4", "diet": "Omnivore", "origin": "Central America"},
	"mosquito_fish": {"latin": "Gambusia affinis", "water": "freshwater", "temp": "16–26 °C", "ph": "7.0–8.2", "diet": "Micro-predator", "origin": "North America"},
	"mudsifter": {"latin": "Misgurnus anguillicaudatus", "water": "freshwater", "temp": "16–24 °C", "ph": "6.5–7.8", "diet": "Omnivore", "origin": "East Asia"},
	"neon_tetra": {"latin": "Paracheirodon innesi", "water": "freshwater", "temp": "21–25 °C", "ph": "6.0–7.2", "diet": "Omnivore", "origin": "Western Amazon"},
	"oscar": {"latin": "Astronotus ocellatus", "water": "freshwater", "temp": "24–28 °C", "ph": "6.5–7.8", "diet": "Carnivore", "origin": "Amazon Basin"},
	"otocinclus": {"latin": "Otocinclus vittatus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.5–7.5", "diet": "Algae grazer", "origin": "South America"},
	"pajama_cardinal": {"latin": "Sphaeramia nematoptera", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Carnivore", "origin": "Western Pacific Reef"},
	"panda_cory": {"latin": "Corydoras panda", "water": "freshwater", "temp": "21–25 °C", "ph": "6.2–7.4", "diet": "Omnivore", "origin": "Peru"},
	"panda_garra": {"latin": "Garra flavatra", "water": "freshwater", "temp": "21–25 °C", "ph": "6.8–7.8", "diet": "Algae grazer", "origin": "Myanmar"},
	"paradise_fish": {"latin": "Macropodus opercularis", "water": "freshwater", "temp": "18–25 °C", "ph": "6.2–7.8", "diet": "Omnivore", "origin": "East Asia"},
	"pea_puffer": {"latin": "Carinotetraodon travancoricus", "water": "freshwater", "temp": "24–27 °C", "ph": "6.8–7.8", "diet": "Invertivore", "origin": "Kerala, India"},
	"peacock": {"latin": "Aulonocara jacobfreibergi", "water": "freshwater", "temp": "24–28 °C", "ph": "7.8–8.6", "diet": "Omnivore", "origin": "Lake Malawi"},
	"peacock_gudgeon": {"latin": "Tateurndina ocellicauda", "water": "freshwater", "temp": "23–26 °C", "ph": "6.8–7.6", "diet": "Micro-predator", "origin": "Papua New Guinea"},
	"pearl_gourami": {"latin": "Trichopodus leerii", "water": "freshwater", "temp": "24–28 °C", "ph": "6.0–7.6", "diet": "Omnivore", "origin": "Southeast Asia"},
	"penguin_tetra": {"latin": "Thayeria boehlkei", "water": "freshwater", "temp": "23–27 °C", "ph": "6.0–7.6", "diet": "Omnivore", "origin": "Amazon Basin"},
	"platy": {"latin": "Xiphophorus maculatus", "water": "freshwater", "temp": "22–26 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Central America"},
	"pufferfish": {"latin": "Colomesus asellus", "water": "freshwater", "temp": "24–28 °C", "ph": "6.5–7.5", "diet": "Invertivore", "origin": "Amazon Basin"},
	"pygmy_cory": {"latin": "Corydoras pygmaeus", "water": "freshwater", "temp": "22–26 °C", "ph": "6.4–7.4", "diet": "Omnivore", "origin": "Madeira Basin"},
	"ram": {"latin": "Mikrogeophagus ramirezi", "water": "freshwater", "temp": "26–30 °C", "ph": "5.5–7.0", "diet": "Omnivore", "origin": "Orinoco Basin"},
	"red_tail_shark": {"latin": "Epalzeorhynchos bicolor", "water": "freshwater", "temp": "24–27 °C", "ph": "6.5–7.6", "diet": "Omnivore", "origin": "Thailand"},
	"reedfish": {"latin": "Erpetoichthys calabaricus", "water": "freshwater", "temp": "23–28 °C", "ph": "6.5–7.6", "diet": "Carnivore", "origin": "West Africa"},
	"reef_fish": {"latin": "Pseudanthias squamipinnis", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Omnivore", "origin": "Indo-Pacific Reef"},
	"ropefish": {"latin": "Erpetoichthys calabaricus", "water": "freshwater", "temp": "23–28 °C", "ph": "6.5–7.6", "diet": "Carnivore", "origin": "West Africa"},
	"royal_gramma": {"latin": "Gramma loreto", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Carnivore", "origin": "Caribbean Reef"},
	"rummy_nose": {"latin": "Hemigrammus rhodostomus", "water": "freshwater", "temp": "24–28 °C", "ph": "5.8–7.0", "diet": "Omnivore", "origin": "Amazon Basin"},
	"sailfin_molly": {"latin": "Poecilia velifera", "water": "brackish", "temp": "24–28 °C", "ph": "7.5–8.5", "diet": "Herbivore", "origin": "Yucatan Peninsula"},
	"scissortail": {"latin": "Rasbora trilineata", "water": "freshwater", "temp": "23–27 °C", "ph": "6.2–7.4", "diet": "Omnivore", "origin": "Southeast Asia"},
	"severum": {"latin": "Heros efasciatus", "water": "freshwater", "temp": "24–28 °C", "ph": "6.0–7.4", "diet": "Omnivore", "origin": "Amazon Basin"},
	"silver_dollar": {"latin": "Metynnis argenteus", "water": "freshwater", "temp": "24–28 °C", "ph": "6.0–7.5", "diet": "Herbivore", "origin": "South America"},
	"snakehead": {"latin": "Channa bleheri", "water": "freshwater", "temp": "18–24 °C", "ph": "6.2–7.4", "diet": "Carnivore", "origin": "Assam, India"},
	"sparkling_gourami": {"latin": "Trichopsis pumila", "water": "freshwater", "temp": "25–28 °C", "ph": "6.0–7.2", "diet": "Micro-predator", "origin": "Southeast Asia"},
	"sterbai_cory": {"latin": "Corydoras sterbai", "water": "freshwater", "temp": "24–28 °C", "ph": "6.2–7.6", "diet": "Omnivore", "origin": "Guapore Basin"},
	"sunset_platy": {"latin": "Xiphophorus maculatus", "water": "freshwater", "temp": "22–26 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Central America"},
	"swordtail": {"latin": "Xiphophorus hellerii", "water": "freshwater", "temp": "22–26 °C", "ph": "7.0–8.2", "diet": "Omnivore", "origin": "Central America"},
	"synodontis": {"latin": "Synodontis petricola", "water": "freshwater", "temp": "24–27 °C", "ph": "7.8–8.8", "diet": "Omnivore", "origin": "Lake Tanganyika"},
	"tiger_barb": {"latin": "Puntigrus tetrazona", "water": "freshwater", "temp": "22–26 °C", "ph": "6.2–7.6", "diet": "Omnivore", "origin": "Sumatra / Borneo"},
	"upside_down_cat": {"latin": "Synodontis nigriventris", "water": "freshwater", "temp": "23–27 °C", "ph": "6.2–7.5", "diet": "Omnivore", "origin": "Congo Basin"},
	"watchman_goby": {"latin": "Cryptocentrus cinctus", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Carnivore", "origin": "Indo-Pacific Reef"},
	"white_cloud": {"latin": "Tanichthys albonubes", "water": "freshwater", "temp": "16–22 °C", "ph": "6.5–7.8", "diet": "Omnivore", "origin": "Southern China"},
	"yellow_lab": {"latin": "Labidochromis caeruleus", "water": "freshwater", "temp": "24–28 °C", "ph": "7.8–8.6", "diet": "Omnivore", "origin": "Lake Malawi"},
	"yellow_tang": {"latin": "Zebrasoma flavescens", "water": "saltwater", "temp": "24–26 °C", "ph": "8.1–8.4", "diet": "Herbivore", "origin": "Hawaiian Reef"},
	"yoyo_loach": {"latin": "Botia almorhae", "water": "freshwater", "temp": "24–28 °C", "ph": "6.5–7.6", "diet": "Invertivore", "origin": "Northern India"},
}


static func field_guide_for(species_key: String) -> Dictionary:
	return FIELD_GUIDE.get(SpeciesCatalog.canonical_key(species_key), {}) as Dictionary


static func display_label(species_key: String) -> String:
	return species_key.replace("_", " ").capitalize()