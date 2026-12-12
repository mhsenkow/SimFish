class_name SpeciesCatalog
extends RefCounted

# Canonical read-only playable species registry and alias resolver (Item 34).
#
# DISTINCTION — do not confuse the two registries:
#   - SpeciesCatalog (this class): read-only canonical registry of the 100
#     playable fish species templates (TankConfig.SPECIES_LIBRARY +
#     FishSpeciesData + FishDepthBands + FishTiming) and legacy/morph aliases.
#   - SpeciesLibrary (autoload scripts/species_library.gd): mutable player
#     genotype journal tracking emergent discoveries per tank and globally.

# Note: convenience accessors below load target scripts on demand so
# FishSpeciesData and FishDepthBands can call SpeciesCatalog.canonical_key()
# without any static preload cycle.

# Legacy, shorthand, and morph/variety aliases -> canonical SPECIES_LIBRARY key.
# Reconciles the 14 short aliases previously duplicated in FishSpeciesData and
# the 39 non-roster morph/common-name keys previously drifting in FishDepthBands.
const SPECIES_ALIASES: Dictionary = {
	# Short / legacy aliases (formerly in FishSpeciesData._FAMILY_BY_SPECIES)
	"badis": "peacock_gudgeon",
	"figure_eight": "figure_eight_puffer",
	"gar": "freshwater_gar",
	"garra": "panda_garra",
	"gourami": "dwarf_gourami",
	"hatchetfish": "marble_hatchetfish",
	"knifefish": "black_ghost_knifefish",
	"kuhli": "kuhli_loach",
	"molly": "marble_molly",
	"oto": "otocinclus",
	"pleco": "bristlenose_pleco",
	"rainbow_shark": "red_tail_shark",
	"rasbora": "harlequin_rasbora",
	"siamese_algae_eater": "panda_garra",
	# Morph / common-name / unshipped-variant aliases (formerly in FishDepthBands)
	"alien_betta": "betta",
	"apistogramma": "apisto",
	"balloon_molly": "black_balloon_molly",
	"black_moor_goldfish": "fantail_goldfish",
	"black_neon_tetra": "black_neon",
	"black_skirt_tetra": "lemon_tetra",
	"bloodfin_tetra": "rummy_nose",
	"bronze_cory": "corydoras",
	"celestial_pearl_danio": "galaxy_rasbora",
	"clown_killifish": "killifish",
	"dalmatian_molly": "marble_molly",
	"denison_barb": "cherry_barb",
	"diamond_tetra": "congo_tetra",
	"dumbo_guppy": "guppy",
	"electric_blue_acara": "ram",
	"emperor_tetra": "congo_tetra",
	"german_blue_ram": "ram",
	"glowlight_tetra": "glowlight",
	"green_neon_tetra": "neon_tetra",
	"koi_angelfish": "angelfish",
	"koi_betta": "betta",
	"kribensis": "krib",
	"longfin_danio": "danio",
	"medaka": "killifish",
	"moscow_blue_guppy": "guppy",
	"neon_dwarf_rainbow": "boesemani_rainbow",
	"oranda_goldfish": "fantail_goldfish",
	"pearl_danio": "danio",
	"ranchu_goldfish": "fantail_goldfish",
	"rosy_barb": "cherry_barb",
	"ryukin_goldfish": "fantail_goldfish",
	"scarlet_badis": "peacock_gudgeon",
	"serpae_tetra": "ember_tetra",
	"sparkle_killifish": "killifish",
	"turquoise_discus": "discus",
	"yellow_lab_cichlid": "yellow_lab",
	"zebra_danio": "danio",
	"zebra_pleco": "bristlenose_pleco",
}


static func canonical_key(species_key: String) -> String:
	var k: String = species_key.strip_edges().to_lower()
	return String(SPECIES_ALIASES.get(k, k))


static func _species_data() -> Script:
	return load("res://scripts/fish_species_data.gd") as Script


static func is_canonical(species_key: String) -> bool:
	var sd: Script = _species_data()
	return sd.FIELD_GUIDE.has(species_key.strip_edges().to_lower())


static func all_species_keys() -> Array[String]:
	var sd: Script = _species_data()
	var out: Array[String] = []
	for k: Variant in sd.FIELD_GUIDE.keys():
		out.append(String(k))
	out.sort()
	return out


static func field_guide(species_key: String) -> Dictionary:
	var sd: Script = _species_data()
	return sd.field_guide_for(canonical_key(species_key))


static func family(species_key: String, body_shape: String = "fusiform") -> String:
	var sd: Script = _species_data()
	return sd.family_for(canonical_key(species_key), body_shape)


static func depth_band(species_key: String) -> Vector2:
	var db: Script = load("res://scripts/fish_depth_bands.gd")
	return db.band_for({"species": canonical_key(species_key)})


static func locomotion(species_key: String) -> Dictionary:
	var tm: Script = load("res://scripts/fish_timing.gd")
	return tm.SPECIES_LOCOMOTION.get(canonical_key(species_key), {}) as Dictionary
