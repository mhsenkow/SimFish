extends SceneTree

# PA-D06 — seed/spore bank → habit-correct juveniles (not generic stem seedlings).
# NATURALISM #393 consume: germinants keep parent-guild growth_habit.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_habit_juveniles")
	var host := Node3D.new()
	root.add_child(host)

	_check_prepare_pins_guild(t)
	_check_mutate_sport_repaired(t)
	_check_live_seedlings(t, host)
	_check_spore_juvenile(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _library_cfg(species_id: String) -> Dictionary:
	var entry: Dictionary = RealSpeciesLibrary.by_id().get(species_id, {})
	var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
	genome["species_id"] = species_id
	genome["from_seed_bank"] = true
	genome["autonomous_spread"] = true
	genome["asymmetry_seed"] = 9001
	return genome


func _check_prepare_pins_guild(t: TestSupport.Suite) -> void:
	var cases: Array = [
		["crypt_wendtii_green", PlantGenome.HABIT_ROSETTE, "seed"],
		["rotala_rotundifolia", PlantGenome.HABIT_ERECT, "seed"],
		["monte_carlo", PlantGenome.HABIT_CARPET, "seed"],
		["vallisneria_spiralis", PlantGenome.HABIT_RIBBON, "seed"],
		["anubias_nana", PlantGenome.HABIT_EPIPHYTE, "seed"],
		["java_moss", PlantGenome.HABIT_EPIPHYTE, "spore"],
		["java_fern", PlantGenome.HABIT_EPIPHYTE, "spore"],
	]
	for row in cases:
		var sid: String = String(row[0])
		var want_habit: String = String(row[1])
		var want_origin: String = String(row[2])
		var mode: String = PlantGenome.REPRO_SPORE if want_origin == "spore" \
			else PlantGenome.REPRO_SEED
		var raw: Dictionary = _library_cfg(sid)
		# Strip habit so prepare must restore from library / guild derive.
		raw.erase("growth_habit")
		raw["growth_habit"] = PlantGenome.HABIT_ERECT
		raw["is_carpet"] = false
		if want_habit != PlantGenome.HABIT_EPIPHYTE:
			raw["is_epiphyte"] = false
		var kid: Dictionary = PlantGenome.prepare_sexual_juvenile(raw, mode)
		t.equals(String(kid.growth_habit), want_habit,
			"%s juvenile habit → %s (got %s)" % [sid, want_habit, kid.growth_habit])
		t.equals(int(kid.get("spawn_initial_height", -1)), 1,
			"%s seedling height is 1" % sid)
		t.equals(String(kid.get("origin", "")), want_origin,
			"%s origin stamp is %s" % [sid, want_origin])
		if want_habit == PlantGenome.HABIT_CARPET:
			t.check(bool(kid.is_carpet), "%s carpet mirror on" % sid)
		if want_habit == PlantGenome.HABIT_EPIPHYTE:
			t.check(bool(kid.is_epiphyte), "%s epiphyte mirror on" % sid)
		if want_origin == "spore":
			t.equals(String(kid.repro_mode), PlantGenome.REPRO_SPORE,
				"%s spore repro_mode" % sid)
			t.check(not bool(kid.uses_flowering), "%s spore never flowers" % sid)


func _check_mutate_sport_repaired(t: TestSupport.Suite) -> void:
	# Sexual mutate can rare-sport growth_habit; prepare must re-pin guild.
	var base: Dictionary = _library_cfg("crypt_wendtii_green")
	var repaired: int = 0
	for _i in 48:
		var mut: Dictionary = PlantGenome.mutate(base, PlantGenome.REPRO_SEED)
		mut["growth_habit"] = PlantGenome.HABIT_ERECT
		mut["from_seed_bank"] = true
		var kid: Dictionary = PlantGenome.prepare_sexual_juvenile(
			mut, PlantGenome.REPRO_SEED)
		if String(kid.growth_habit) == PlantGenome.HABIT_ROSETTE:
			repaired += 1
	t.check(repaired == 48,
		"crypt seed juveniles re-pin rosette after erect sport (%d/48)" % repaired)


func _check_live_seedlings(t: TestSupport.Suite, host: Node3D) -> void:
	var live: Array = [
		["crypt_wendtii_green", PlantGenome.HABIT_ROSETTE, true, false],
		["rotala_rotundifolia", PlantGenome.HABIT_ERECT, false, false],
		["monte_carlo", PlantGenome.HABIT_CARPET, false, true],
		["vallisneria_spiralis", PlantGenome.HABIT_RIBBON, false, false],
	]
	for row in live:
		var sid: String = String(row[0])
		var want: String = String(row[1])
		var want_rosette: bool = bool(row[2])
		var want_carpet: bool = bool(row[3])
		var cfg: Dictionary = PlantGenome.prepare_sexual_juvenile(
			_library_cfg(sid), PlantGenome.REPRO_SEED)
		# Force a wrong habit into init params before prepare — already prepared.
		var p: Plant = PlantScript.new() as Plant
		host.add_child(p)
		p.water_surface_y = 50.0
		p.init(maxi(1, int(cfg.get("spawn_initial_height", 1))), cfg)
		t.equals(p.growth_habit, want,
			"%s live seedling growth_habit" % sid)
		t.equals(p.is_rosette(), want_rosette,
			"%s is_rosette()=%s" % [sid, want_rosette])
		t.equals(p.is_carpet, want_carpet, "%s is_carpet=%s" % [sid, want_carpet])
		t.check(not p.uses_stem_skeleton() or want == PlantGenome.HABIT_ERECT,
			"%s stem skeleton only for erect (skeleton=%s habit=%s)" \
				% [sid, p.uses_stem_skeleton(), p.growth_habit])
		p.queue_free()


func _check_spore_juvenile(t: TestSupport.Suite, host: Node3D) -> void:
	for sid in ["java_moss", "java_fern"]:
		var mist: Dictionary = _library_cfg(sid)
		mist.erase("from_seed_bank")
		mist["from_spore_mist"] = true
		mist["repro_mode"] = PlantGenome.REPRO_SPORE
		mist["growth_habit"] = PlantGenome.HABIT_ERECT
		var cfg: Dictionary = PlantGenome.prepare_sexual_juvenile(
			mist, PlantGenome.REPRO_SPORE)
		t.equals(String(cfg.growth_habit), PlantGenome.HABIT_EPIPHYTE,
			"%s mist lot re-pins epiphyte" % sid)
		t.equals(String(cfg.get("origin", "")), "spore",
			"%s mist origin is spore" % sid)
		var p: Plant = PlantScript.new() as Plant
		host.add_child(p)
		p.water_surface_y = 50.0
		p.init(1, cfg)
		t.equals(p.growth_habit, PlantGenome.HABIT_EPIPHYTE,
			"%s spore juvenile is epiphyte" % sid)
		t.check(p.is_epiphyte, "%s spore juvenile is_epiphyte" % sid)
		t.check(not p.uses_flowering, "%s spore juvenile never flowers" % sid)
		t.check(not p.uses_stem_skeleton(),
			"%s spore juvenile is not a stem skeleton" % sid)
		p.queue_free()
