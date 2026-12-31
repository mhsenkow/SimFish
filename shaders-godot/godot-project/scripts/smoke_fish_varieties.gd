extends SceneTree


class StockWorld extends Node3D:
	var stocked: Array = []
	var limit: int = 30
	var last_spawn_failure: String = "Stock limit reached"

	func spawn_library_entry(genome: Dictionary, organism_type: String) -> bool:
		if stocked.size() >= limit:
			return false
		stocked.append({"genome": genome, "type": organism_type})
		return true


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("fish_varieties")
	var cfg: Node = root.get_node("TankConfig")
	var catalog: Dictionary = cfg.get("SPECIES_LIBRARY")
	var panel: Control = load("res://scripts/library_panel.gd").new()
	root.add_child(panel)
	var rows: Array = panel._fish_species_entries()
	t.check(rows.size() == catalog.size(), "library exposes every playable fish")
	for key: String in ["bubble_eye_goldfish", "fantail_goldfish", "black_balloon_molly", "oscar", "neon_tetra", "clownfish", "yellow_tang"]:
		var g: Dictionary = catalog[key]["genome"].duplicate(true)
		var matched: bool = false
		for row: Dictionary in rows:
			if row["genome"]["species"] == key:
				matched = true
				t.check(row["genome"]["base_color"] == g["base_color"], key + " preview uses stocking color")
		t.check(matched, key + " selectable")
		g["sex"] = 0
		g["id"] = "variety_test_" + key
		var fish := Fish.new()
		root.add_child(fish)
		fish.init_genome(g)
		var template_color: Color = g["base_color"]
		var hue_gap: float = absf(template_color.h - fish.base_color.h)
		hue_gap = minf(hue_gap, 1.0 - hue_gap)
		t.check(hue_gap < 0.018, key + " stays within species hue range")
		t.check(fish._voxel_builder.handles.size() > 0, key + " builds geometry")
		t.check(fish.get_saved_genome()["species"] == key, key + " persists identity")
		if key == "bubble_eye_goldfish":
			t.check(fish._head_pivot.get_node_or_null("EyeSacLeft") != null, "left sac geometry exists")
			t.check(fish._head_pivot.get_node_or_null("EyeSacRight") != null, "right sac geometry exists")
			t.check(fish._dorsal_pivot.get_child_count() == 0, "bubble-eye has no dorsal geometry")
			t.check(fish.double_tail, "bubble-eye double tail enabled")
			var child: Dictionary = fish.produce_offspring_genome(fish)
			t.approx(child["eye_sac_size"], fish.eye_sac_size, "offspring inherits eye sacs")
			t.check(child["double_tail"] and child["dorsal_absent"], "offspring retains fancy anatomy")
			var restored := Fish.new()
			root.add_child(restored)
			restored.init_genome(fish.get_saved_genome())
			t.approx(restored.eye_sac_size, fish.eye_sac_size, "saved genome restores sacs")
			t.check(restored.double_tail and restored.dorsal_absent, "saved genome restores fins")
			restored.free()
		elif key == "fantail_goldfish":
			t.check(fish._dorsal_pivot.get_child_count() > 0, "fantail retains dorsal geometry")
		elif key == "clownfish" or key == "yellow_tang":
			t.check(not bool(fish.get_saved_genome().get("mixed_morphs", false)), key + " keeps its species rather than rerolling reef morphs")
		fish.free()
	var world := StockWorld.new()
	world.name = "World"
	root.add_child(world)
	panel._selected_key = "species:fish:neon_tetra"
	panel._selected_genome = catalog["neon_tetra"]["genome"].duplicate(true)
	panel._selected_organism_type = "fish"
	panel._spawn_count.value = 6
	panel._on_spawn_pressed()
	t.check(world.stocked.size() == 6, "quantity stocks a school of six")
	world.stocked[0]["genome"]["species"] = "changed"
	t.check(world.stocked[1]["genome"]["species"] == "neon_tetra", "stocked fish receive independent genomes")
	t.check(panel._selected_genome["species"] == "neon_tetra", "stocking preserves catalog selection")
	world.limit = 7
	panel._spawn_count.value = 2
	panel._on_spawn_pressed()
	t.check(world.stocked.size() == 7, "batch stops on spawn refusal")
	t.check(panel._detail_meta.text.contains("1 of 2"), "partial stocking reports actual quantity")
	world.free()

	# Verify all expanded contoured reference forms build within budget + expose pelvic/barbel/sword cues.
	var ref_form = preload("res://scripts/fish_reference_form.gd")
	for extra_key: String in [
		"gold_balloon_molly", "angelfish", "discus", "betta", "halfmoon_betta",
		"crowntail_betta", "pea_puffer", "pufferfish", "corydoras", "panda_cory",
		"clown_loach", "flowerhorn", "swordtail", "pearl_gourami", "rummy_nose",
	]:
		if not catalog.has(extra_key):
			continue
		t.check(ref_form.PROFILES.has(extra_key), extra_key + " registered in FishReferenceForm")
		var eg: Dictionary = catalog[extra_key]["genome"].duplicate(true)
		eg["species"] = extra_key
		eg["sex"] = 0
		var ef := Fish.new()
		root.add_child(ef)
		ef.init_genome(eg)
		var vox: int = ef._voxel_builder.handles.size()
		t.check(vox > 40 and vox <= 520, "%s builds contoured form within budget (%d)" % [extra_key, vox])
		if extra_key in ["angelfish", "pearl_gourami", "betta", "halfmoon_betta", "crowntail_betta", "fantail_goldfish", "discus"]:
			t.check(ef._pelvic_left_pivot.get_child_count() > 0, extra_key + " builds pelvic fin/feeler geometry")
		ef.free()

	# Verify Creature Creator exposes the new fancy anatomy genes.
	var creator: Control = load("res://scripts/creature_creator.gd").new()
	root.add_child(creator)
	var def_g: Dictionary = creator.call("_default_genome_for", 0)
	t.check(def_g.has("eye_sac_size") and def_g.has("dorsal_absent") and def_g.has("double_tail"),
		"CreatureCreator default fish genome includes fancy anatomy fields")
	var preview: SubViewport = creator.get("_preview_viewport")
	t.check(is_instance_valid(preview) and preview.get_parent() == null, "hidden preview is detached")
	creator.free()
	t.check(not is_instance_valid(preview), "detached preview released with creator")
	panel.free()
	quit(t.finish())
