extends SceneTree

# PA-B09 / A09 / NATURALISM #680 — moss architecture_class gate.
# Moss never uses PlantSkeleton / vascular limiter / substrate roots;
# Java moss is a dedicated mat form, not pinnate.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_moss_architecture")
	var host := Node3D.new()
	host.name = "MossArchHost"
	root.add_child(host)

	_check_enrich_gate(t)
	_check_java_mis_tag_fix(t)
	_check_live_plants(t, host)
	_check_library_cohort(t)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _check_enrich_gate(t: TestSupport.Suite) -> void:
	var java: Dictionary = PlantGenome.enrich({
		"species_id": "java_moss",
		"leaf_form": "pinnate",
		"is_epiphyte": true,
		"category": "moss",
	})
	t.equals(String(java.architecture_class), PlantGenome.ARCH_MOSS,
		"java_moss enrich → architecture_class=moss")
	t.equals(String(java.leaf_form), "java_moss",
		"legacy pinnate remaps to java_moss")
	t.equals(String(java.moss_habit), "java", "java moss_habit")
	t.equals(float(java.vascular_transport_rate), 0.0, "moss vascular=0")
	t.check(not bool(java.uses_flowering), "moss never flowers")
	t.check(bool(java.is_epiphyte), "moss stays epiphyte")
	t.equals(String(java.repro_mode), PlantGenome.REPRO_SPORE, "moss spore repro")

	var stem: Dictionary = PlantGenome.enrich({
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"vascular_transport_rate": 0.4,
	})
	t.check(String(stem.architecture_class) != PlantGenome.ARCH_MOSS,
		"stem plant is not moss architecture")


func _check_java_mis_tag_fix(t: TestSupport.Suite) -> void:
	var entry: Dictionary = RealSpeciesLibrary.by_id().get("java_moss", {})
	t.check(not entry.is_empty(), "java_moss catalog entry exists")
	var genome: Dictionary = entry.get("genome", {})
	t.equals(String(genome.get("leaf_form", "")), "java_moss",
		"library java_moss leaf_form is java_moss (not pinnate)")
	t.equals(String(genome.get("architecture_class", "")), "moss",
		"library java_moss pins architecture_class")
	var ctor: String = RealSpeciesLibrary.plant_leaf_constructor("java_moss", genome)
	t.equals(ctor, "java_moss", "java_moss constructor id")
	var tpl: Array = LeafShapes.get_leaf_template("java_moss", {"length": 4})
	t.check(tpl.size() >= 8, "java_moss template builds a tangled mat (%d voxels)" % tpl.size())


func _make(host: Node3D, params: Dictionary, height: int = 3) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(height, params)
	return p


func _check_live_plants(t: TestSupport.Suite, host: Node3D) -> void:
	var java: Plant = _make(host, {
		"species_id": "java_moss",
		"leaf_form": "java_moss",
		"is_epiphyte": true,
		"category": "moss",
		"max_height": 4,
		"asymmetry_seed": 11,
	})
	t.check(java.is_moss_architecture(), "live java is moss architecture")
	t.check(not java.uses_stem_skeleton(), "moss ≠ PlantSkeleton")
	t.equals(java.vascular_transport_rate, 0.0, "live moss vascular=0")
	t.check(not java.uses_flowering, "live moss uses_flowering=false")
	t.equals(java.leaf_form, "java_moss", "live java keeps moss leaf_form")
	# Grow further — must still skip rhizome / skeleton.
	for _i in 4:
		java._grow_one()
	t.check(java.skeleton.node_count() == 0 or not java.uses_stem_skeleton(),
		"grown moss still has no stem skeleton path")
	t.equals(java._rhizome_segments, 0, "moss does not extend rhizome")
	java.free()

	# Even if someone forces pinnate + moss id, enrich remaps and gates.
	var legacy: Plant = _make(host, {
		"species_id": "java_moss",
		"leaf_form": "pinnate",
		"is_epiphyte": true,
		"vascular_transport_rate": 0.8,
		"asymmetry_seed": 22,
	})
	t.check(legacy.is_moss_architecture(), "legacy pinnate java still moss class")
	t.equals(legacy.leaf_form, "java_moss", "legacy live remap to java_moss")
	t.equals(legacy.vascular_transport_rate, 0.0, "forced vascular cleared on moss")
	t.check(not legacy.uses_stem_skeleton(), "legacy java never skeleton")
	legacy.free()

	var christmas: Plant = _make(host, {
		"species_id": "christmas_moss",
		"leaf_form": "christmas_moss",
		"is_epiphyte": true,
		"category": "moss",
		"asymmetry_seed": 33,
	})
	t.check(christmas.is_moss_architecture(), "christmas moss architecture")
	t.check(not christmas.uses_stem_skeleton(), "christmas ≠ skeleton")
	t.equals(christmas.moss_habit, "christmas", "christmas moss_habit")
	christmas.free()

	# Contrast: lance stem still uses skeleton.
	var stem: Plant = _make(host, {
		"leaf_form": "lance",
		"max_height": 20,
		"asymmetry_seed": 44,
	}, 2)
	t.check(stem.uses_stem_skeleton(), "lance stem still uses PlantSkeleton")
	stem.free()


func _check_library_cohort(t: TestSupport.Suite) -> void:
	for e in RealSpeciesLibrary.in_category("moss"):
		var sid: String = String(e.get("id", ""))
		var g: Dictionary = (e.get("genome", {}) as Dictionary).duplicate(true)
		g["species_id"] = sid
		g["category"] = "moss"
		var enriched: Dictionary = PlantGenome.enrich(g)
		t.equals(String(enriched.architecture_class), PlantGenome.ARCH_MOSS,
			"%s enrich → moss architecture" % sid)
		t.equals(float(enriched.vascular_transport_rate), 0.0,
			"%s vascular=0" % sid)
		t.check(not bool(enriched.uses_flowering), "%s no flowering" % sid)
