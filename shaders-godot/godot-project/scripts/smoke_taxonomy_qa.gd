extends SceneTree

# Deep Taxonomy QA gate across all 7 organism kingdoms:
# Fish, Shrimp/Crustaceans, Snails, Plants, Corals/Sessile, Floating Plants, Clams.

const FishScript = preload("res://scripts/fish.gd")
const ShrimpScript = preload("res://scripts/shrimp.gd")
const SnailShell = preload("res://scripts/snail_shell.gd")
const ReferenceForm = preload("res://scripts/fish_reference_form.gd")
const CreatorScript = preload("res://scripts/creature_creator.gd")
const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_taxonomy_qa")
	var host := Node3D.new()
	get_root().add_child(host)

	# 1. Fish taxonomy: 100% coverage across SPECIES_LIBRARY, PROFILES, _FAMILY_BY_SPECIES, FishAnatomyTable.
	var cfg: Node = get_root().get_node_or_null("TankConfig")
	t.check(cfg != null, "TankConfig autoload present")
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY") if cfg != null else {}
	t.check(lib.size() >= 70, "TankConfig.SPECIES_LIBRARY populated (%d)" % lib.size())
	for sk_v in lib.keys():
		var sk: String = String(sk_v)
		t.check(ReferenceForm.PROFILES.has(sk), "fish '%s' has ReferenceForm profile" % sk)
		var fam: String = FishSpeciesData.family_for(sk)
		t.check(FishAnatomyTable.FAMILIES.has(fam), "fish '%s' family '%s' in FishAnatomyTable" % [sk, fam])

	# Marine reef species must not be misclassified as freshwater cichlid/cyprinid.
	for marine_damsel: String in ["clownfish", "pajama_cardinal", "royal_gramma", "green_chromis", "reef_fish"]:
		t.equals(FishSpeciesData.family_for(marine_damsel), "reef_damsel",
			"marine '%s' classified as reef_damsel" % marine_damsel)
	for marine_tang: String in ["yellow_tang", "blue_hippo_tang", "coral_beauty"]:
		t.equals(FishSpeciesData.family_for(marine_tang), "reef_tang",
			"marine '%s' classified as reef_tang" % marine_tang)

	# Clade-constrained breeding shapes.
	t.check("depressed" not in FishSpeciesData.allowed_shapes_for_clade("kuhli_loach", "anguilliform"),
		"kuhli_loach clade forbids depressed/flatfish mutation")
	t.equals(FishSpeciesData.allowed_shapes_for_clade("pea_puffer", "globiform"),
		["globiform"] as Array[String], "pea_puffer clade locked to globiform")
	t.equals(FishSpeciesData.allowed_shapes_for_clade("angelfish", "compressed"),
		["compressed"] as Array[String], "angelfish clade locked to compressed")

	# 2. Shrimp / Crustacean presets (12).
	var valid_shrimp_shapes: Array[String] = ["caridean", "crab", "lobster", "mantis"]
	t.check(CreatorScript.SHRIMP_SPECIES_PRESETS.size() >= 10, "shrimp presets populated")
	for item_v in CreatorScript.SHRIMP_SPECIES_PRESETS:
		var item: Dictionary = item_v
		var pid: String = String(item.get("id", ""))
		var g: Dictionary = (item.get("genome", {}) as Dictionary).duplicate(true)
		t.check(String(g.get("body_shape", "")) in valid_shrimp_shapes,
			"shrimp preset '%s' valid body_shape" % pid)
		t.in_range(float(g.get("adult_voxel_scale", 0.0)), 0.06, 0.30,
			"shrimp preset '%s' scale in bounds" % pid)
		var s: Node3D = ShrimpScript.new()
		host.add_child(s)
		s.init_genome(g)
		t.check(s.get_child_count() > 0, "shrimp preset '%s' built 3D geometry" % pid)
		s.queue_free()

	# 3. Snail presets (10) + prosobranch vs pulmonate operculum accuracy.
	var pulmonates: Array[String] = ["red_ramshorn", "freshwater_limpet"]
	t.check(CreatorScript.SNAIL_SPECIES_PRESETS.size() >= 10, "snail presets populated")
	for item_v in CreatorScript.SNAIL_SPECIES_PRESETS:
		var item: Dictionary = item_v
		var pid: String = String(item.get("id", ""))
		var g: Dictionary = item.get("genome", {})
		var expected_op: bool = pid not in pulmonates
		t.equals(bool(g.get("operculum", false)), expected_op,
			"snail preset '%s' operculum=%s matches taxonomy" % [pid, str(expected_op)])
		var shell_host := Node3D.new()
		host.add_child(shell_host)
		var box_count: Array[int] = [0]
		SnailShell.build(shell_host, g, func(_p: Node3D, _pos: Vector3, _sz: Vector3, _col: Color) -> void:
			box_count[0] += 1
		)
		t.check(box_count[0] > 0, "snail preset '%s' built shell voxels (%d)" % [pid, box_count[0]])
		shell_host.queue_free()

	# 4. Plant presets via RealSpeciesLibrary.
	var plant_entries: Array = RealSpeciesLibrary.entries()
	var non_floating_plants: int = 0
	for entry_v in plant_entries:
		var entry: Dictionary = entry_v
		if String(entry.get("category", "")) == "floating":
			continue
		non_floating_plants += 1
		var pid: String = String(entry.get("id", ""))
		var g: Dictionary = entry.get("genome", {})
		t.check(not String(entry.get("common_name", "")).is_empty(), "plant '%s' has common_name" % pid)
		t.check(g.has("leaf_form"), "plant '%s' defines leaf_form" % pid)
	t.check(non_floating_plants >= 20, "RealSpeciesLibrary has >=20 aquatic plants (%d)" % non_floating_plants)

	# 5. Coral / Sessile, Floating, and Clam presets.
	t.check(CreatorScript.CORAL_SPECIES_PRESETS.size() >= 8, "coral/sessile presets populated")
	for item_v in CreatorScript.CORAL_SPECIES_PRESETS:
		var item: Dictionary = item_v
		var g: Dictionary = item.get("genome", {})
		t.check(not String(g.get("coral_form", "")).is_empty(),
			"coral preset '%s' has coral_form" % String(item.get("id", "")))
		t.in_range(float(g.get("max_height", 0.0)), 4.0, 28.0,
			"coral preset '%s' height in bounds" % String(item.get("id", "")))

	t.check(CreatorScript.FLOATING_SPECIES_PRESETS.size() >= 5, "floating presets populated")
	for item_v in CreatorScript.FLOATING_SPECIES_PRESETS:
		var item: Dictionary = item_v
		var g: Dictionary = item.get("genome", {})
		t.check(String(g.get("morph", "")) in ["duckweed", "frogbit", "salvinia", "water_lettuce"],
			"floating preset '%s' valid morph" % String(item.get("id", "")))

	t.check(CreatorScript.CLAM_SPECIES_PRESETS.size() >= 4, "clam presets populated")
	for item_v in CreatorScript.CLAM_SPECIES_PRESETS:
		var item: Dictionary = item_v
		var g: Dictionary = item.get("genome", {})
		t.in_range(float(g.get("shell_size", 0.0)), 0.5, 1.6,
			"clam preset '%s' shell_size in bounds" % String(item.get("id", "")))

	# 6. Fish form_template survival check.
	var parent_a: Node3D = FishScript.new()
	host.add_child(parent_a)
	parent_a.init_genome({"species": "custom_fish", "form_template": "kuhli_loach", "body_shape": "anguilliform"})
	t.equals(parent_a.form_template, "kuhli_loach", "Fish.init_genome preserves form_template")
	parent_a.queue_free()

	host.queue_free()
	quit(t.finish())
