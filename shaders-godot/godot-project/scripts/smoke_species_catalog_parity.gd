extends SceneTree

# Key-parity smoke test for the unified SpeciesCatalog (Item 34).
# Asserts 1:1 key parity across TankConfig.SPECIES_LIBRARY, FishDepthBands.BANDS,
# FishSpeciesData._FAMILY_BY_SPECIES, and FishSpeciesData.FIELD_GUIDE, plus
# validates every FishTiming override and SpeciesCatalog.SPECIES_ALIASES target.

const DepthBands := preload("res://scripts/fish_depth_bands.gd")
const SpeciesData := preload("res://scripts/fish_species_data.gd")
const Timing := preload("res://scripts/fish_timing.gd")


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_species_catalog_parity")

	var tc: Node = AppServices.tank_config()
	t.check(tc != null, "TankConfig autoload present")
	var roster: Dictionary = tc.SPECIES_LIBRARY
	t.check(roster.size() == 100, "SPECIES_LIBRARY has 100 playable species (got %d)" % roster.size())

	# 1. Exact 1:1 parity across BANDS, _FAMILY_BY_SPECIES, and FIELD_GUIDE
	var bands_keys: Array = DepthBands.BANDS.keys()
	var fam_keys: Array = SpeciesData._FAMILY_BY_SPECIES.keys()
	var guide_keys: Array = SpeciesData.FIELD_GUIDE.keys()
	t.equals(bands_keys.size(), roster.size(), "FishDepthBands.BANDS count matches SPECIES_LIBRARY")
	t.equals(fam_keys.size(), roster.size(), "FishSpeciesData._FAMILY_BY_SPECIES count matches SPECIES_LIBRARY")
	t.equals(guide_keys.size(), roster.size(), "FishSpeciesData.FIELD_GUIDE count matches SPECIES_LIBRARY")

	var missing_bands: Array[String] = []
	var missing_fam: Array[String] = []
	var missing_guide: Array[String] = []
	for k in roster.keys():
		var sk: String = String(k)
		if not DepthBands.BANDS.has(sk):
			missing_bands.append(sk)
		if not SpeciesData._FAMILY_BY_SPECIES.has(sk):
			missing_fam.append(sk)
		if not SpeciesData.FIELD_GUIDE.has(sk):
			missing_guide.append(sk)
	t.check(
		missing_bands.is_empty(),
		"No SPECIES_LIBRARY key missing from BANDS: %s" % str(missing_bands),
	)
	t.check(
		missing_fam.is_empty(),
		"No SPECIES_LIBRARY key missing from _FAMILY_BY_SPECIES: %s" % str(missing_fam),
	)
	t.check(
		missing_guide.is_empty(),
		"No SPECIES_LIBRARY key missing from FIELD_GUIDE: %s" % str(missing_guide),
	)

	var extra_bands: Array[String] = []
	for k in bands_keys:
		if not roster.has(String(k)):
			extra_bands.append(String(k))
	var extra_fam: Array[String] = []
	for k in fam_keys:
		if not roster.has(String(k)):
			extra_fam.append(String(k))
	t.check(extra_bands.is_empty(), "No phantom keys in BANDS: %s" % str(extra_bands))
	t.check(extra_fam.is_empty(), "No phantom keys in _FAMILY_BY_SPECIES: %s" % str(extra_fam))

	# 2. Every FishTiming species override must reference a canonical roster key
	var timing_tables: Dictionary = {
		"SPECIES_LOCOMOTION": Timing.SPECIES_LOCOMOTION,
		"SPECIES_BOUTS": Timing.SPECIES_BOUTS,
		"SPECIES_DIEL": Timing.SPECIES_DIEL,
	}
	for tbl_name in timing_tables.keys():
		var tbl: Dictionary = timing_tables[tbl_name]
		var bad: Array[String] = []
		for k in tbl.keys():
			if not roster.has(String(k)):
				bad.append(String(k))
		t.check(bad.is_empty(), "FishTiming.%s keys are all canonical: %s" % [String(tbl_name), str(bad)])

	# 3. Every alias in SpeciesCatalog.SPECIES_ALIASES resolves to a canonical key
	var bad_aliases: Array[String] = []
	var colliding_aliases: Array[String] = []
	for alias_k in SpeciesCatalog.SPECIES_ALIASES.keys():
		var ak: String = String(alias_k)
		var target: String = String(SpeciesCatalog.SPECIES_ALIASES[ak])
		if not roster.has(target):
			bad_aliases.append("%s->%s" % [ak, target])
		if roster.has(ak):
			colliding_aliases.append(ak)
	t.check(bad_aliases.is_empty(), "All SPECIES_ALIASES targets exist in roster: %s" % str(bad_aliases))
	t.check(
		colliding_aliases.is_empty(),
		"No alias collides with a canonical roster key: %s" % str(colliding_aliases),
	)

	# 4. Alias resolution works seamlessly through FishDepthBands and FishSpeciesData
	t.equals(SpeciesCatalog.canonical_key("gar"), "freshwater_gar", "alias gar -> freshwater_gar")
	t.equals(
		SpeciesCatalog.canonical_key("celestial_pearl_danio"),
		"galaxy_rasbora",
		"alias cpd -> galaxy_rasbora",
	)
	t.check(DepthBands.band_for({"species": "german_blue_ram"}).x >= 0.0, "alias resolves depth band")
	t.equals(SpeciesData.family_for("kribensis"), "angel_disc", "alias resolves family")
	t.check(not SpeciesData.field_guide_for("oto").is_empty(), "alias resolves field guide")

	quit(t.finish())
