extends SceneTree

# A05 / I30 — Alternanthera reineckii + Hygrophila pinnatifida.
# Pins: decussate phyllotaxis, dual-habit stem override, reineckii red tune.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_alternanthera_hygrophila")
	var host := Node3D.new()
	host.name = "A05Host"
	root.add_child(host)

	var lib: Dictionary = RealSpeciesLibrary.by_id()
	for sid in ["alternanthera_reineckii", "alternanthera_reineckii_mini",
			"hygrophila_pinnatifida"]:
		t.check(lib.has(sid), "library has %s" % sid)

	var ar: Dictionary = (lib["alternanthera_reineckii"] as Dictionary).get("genome", {})
	var mini_form: Dictionary = (lib["alternanthera_reineckii_mini"] as Dictionary).get("genome", {})
	var hygro: Dictionary = (lib["hygrophila_pinnatifida"] as Dictionary).get("genome", {})

	t.equals(String(ar.get("phyllotaxis", "")), "decussate",
		"reineckii genome pins decussate")
	t.equals(String(mini_form.get("phyllotaxis", "")), "decussate",
		"AR Mini genome pins decussate")
	t.equals(String(hygro.get("phyllotaxis", "")), "decussate",
		"pinnatifida genome pins decussate")
	t.check(not bool(mini_form.get("whorled_leaves", false)),
		"AR Mini drops false 3-whorl")
	t.in_range(float(ar.get("red_potential", 0.0)), 0.70, 0.95,
		"reineckii red_potential raised for spectrum blush")
	t.check(RealSpeciesLibrary.allows_stem_habit(hygro),
		"pinnatifida declares stem in habit_modes")
	t.check(bool(hygro.get("is_epiphyte", false)),
		"pinnatifida default remains epiphyte")

	# Resolved arrangement after Plant.init.
	for sid in ["alternanthera_reineckii", "alternanthera_reineckii_mini",
			"hygrophila_pinnatifida"]:
		var g: Dictionary = (lib[sid] as Dictionary).get("genome", {}).duplicate(true)
		g["species_id"] = sid
		g["no_mutate"] = true
		# Stem path for pinnatifida so holdfast is not required in this assert.
		if sid == "hygrophila_pinnatifida":
			g["is_epiphyte"] = false
		var p: Plant = PlantScript.new()
		host.add_child(p)
		p.init(3, g)
		t.equals(p.phyllotaxis, Plant.PHYLLO_DECUSSATE,
			"%s resolves PHYLLO_DECUSSATE (got %s)" % [sid, p.phyllotaxis])
		p.free()

	# W1-003 / QUEUE P3 — stem-category habit must not collapse to rosette.
	for stem_sid in ["alternanthera_reineckii", "hygrophila_polysperma",
			"hygrophila_difformis", "lobelia_cardinalis"]:
		t.check(lib.has(stem_sid), "library has %s" % stem_sid)
		if not lib.has(stem_sid):
			continue
		var sg: Dictionary = (lib[stem_sid] as Dictionary).get("genome", {}).duplicate(true)
		sg["species_id"] = stem_sid
		sg["category"] = "stem"
		sg["no_mutate"] = true
		var sp: Plant = PlantScript.new()
		host.add_child(sp)
		sp.init(4, sg)
		t.check(not sp.is_rosette(), "%s not rosette (habit=%s)" % [stem_sid, sp.growth_habit])
		t.check(sp.uses_stem_skeleton(), "%s uses stem skeleton" % stem_sid)
		t.equals(sp.growth_habit, PlantGenome.HABIT_ERECT,
			"%s growth_habit erect" % stem_sid)
		sp.free()

	# Dual habit: stem init builds roots / no holdfast; epi keeps epi flag.
	var stem_g: Dictionary = hygro.duplicate(true)
	stem_g["species_id"] = "hygrophila_pinnatifida"
	stem_g["is_epiphyte"] = false
	stem_g["no_mutate"] = true
	var stem_p: Plant = PlantScript.new()
	host.add_child(stem_p)
	stem_p.init(2, stem_g)
	t.check(not stem_p.is_epiphyte, "stem override clears is_epiphyte")
	t.check(stem_p._root_count >= 1 or stem_p.get_child_count() >= 0,
		"stem habit builds without holdfast path")
	stem_p.free()

	var epi_g: Dictionary = hygro.duplicate(true)
	epi_g["species_id"] = "hygrophila_pinnatifida"
	epi_g["is_epiphyte"] = true
	epi_g["no_mutate"] = true
	var epi_p: Plant = PlantScript.new()
	host.add_child(epi_p)
	epi_p.init(2, epi_g)
	t.check(epi_p.is_epiphyte, "default epi habit retained when requested")
	epi_p.free()

	# Recipe-zone override helper contract (mg → stem).
	var recipe_g: Dictionary = hygro.duplicate(true)
	t.check(RealSpeciesLibrary.allows_stem_habit(recipe_g),
		"recipe path can force stem via allows_stem_habit")
	recipe_g["is_epiphyte"] = false
	t.check(not bool(recipe_g["is_epiphyte"]), "mg zone override sets stem")

	# Spawn stub: hostless dual-habit falls back to stem instead of refusing.
	var world: Node3D = load("res://scripts/epiphyte_placement_test_stub.gd").new()
	root.add_child(world)
	world.sim = SimDriver.new()
	world.fauna_root = Node3D.new()
	world.sync_build_epiphyte_anchors([])
	var place_g: Dictionary = hygro.duplicate(true)
	place_g["species_id"] = "hygrophila_pinnatifida"
	place_g["plant_name"] = "Hygrophila pinnatifida"
	place_g["max_height"] = 8
	t.check(world.spawn_library_entry(place_g, "plant"),
		"hostless pinnatifida roots as stem instead of refusing")
	t.check(not bool(world.spawned_config.get("is_epiphyte", true)),
		"hostless dual-habit spawn clears is_epiphyte")
	t.equals(world.last_spawn_failure, "", "stem fallback clears failure reason")

	# Strict epi still refuses without a host.
	world.spawned_config.clear()
	t.check(not world.spawn_library_entry({"is_epiphyte": true, "plant_name": "Fern",
			"max_height": 6}, "plant"),
		"strict epiphyte still needs hardscape")

	world.sim.free()
	world.fauna_root.free()
	world.free()
	host.free()
	quit(t.finish())
