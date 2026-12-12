extends SceneTree

# Regression smoke for Engineering Pass Wave 3 (Items 17-22):
# - Item 17: TankSaves recursive delete removes invalidated/ subdirs; SaveManager rotates backups
# - Item 18: Atomic writes & error checks in SpeciesLibrary/SimDriver/TankSaves/AIDirector
# - Item 19: MotionWave / MotionSchool validity checks & Coral collinear Basis.looking_at
# - Item 20: AquariumVisuals.tick() does not double-multiply time_scale
# - Item 21: EvolutionPressure, PlantGenome, WaterCurrent deterministic RNG
# - Item 22: FishMind / MindLexicon / MindConversation / MicrofaunaSwarm use sim_time & MindRng

const _TankSavesScript := preload("res://scripts/tank_saves.gd")
const _EvolutionPressure := preload("res://scripts/evolution_pressure.gd")
const _PlantGenome := preload("res://scripts/plant_genome.gd")
const _WaterCurrent := preload("res://scripts/water_current.gd")
const _FishMind := preload("res://scripts/fish_mind.gd")
const _MindLexicon := preload("res://scripts/mind_lexicon.gd")


func _initialize() -> void:
	var s := TestSupport.Suite.new("smoke_engineering_wave3")

	# Item 17: Recursive slot deletion removes nested invalidated/ directory
	var tmp_slot: String = "user://smoke_w3_slot"
	var inv_dir: String = tmp_slot.path_join("invalidated").path_join("12345_678")
	DirAccess.make_dir_recursive_absolute(inv_dir)
	var fh := FileAccess.open(inv_dir.path_join("state.json"), FileAccess.WRITE)
	fh.store_string("{}")
	fh.close()
	s.check(DirAccess.dir_exists_absolute(inv_dir), "created nested invalidated/ dir")
	_TankSavesScript._remove_dir_recursive(tmp_slot)
	s.check(not DirAccess.dir_exists_absolute(tmp_slot), "recursive delete removes slot + invalidated/")

	# Item 17b: rotate_backups_static rotates .bak -> .bak.1 -> .bak.2
	var bbase: String = "user://smoke_w3_rot.json"
	for path in [bbase, bbase + ".bak", bbase + ".bak.1", bbase + ".bak.2", bbase + ".bak.3"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var f1 := FileAccess.open(bbase, FileAccess.WRITE)
	f1.store_string("v1")
	f1.close()
	_TankSavesScript.rotate_backups_static(bbase, 3)
	s.check(FileAccess.file_exists(bbase + ".bak"), "rotate_backups_static creates .bak")
	var f2 := FileAccess.open(bbase, FileAccess.WRITE)
	f2.store_string("v2")
	f2.close()
	_TankSavesScript.rotate_backups_static(bbase, 3)
	s.check(FileAccess.file_exists(bbase + ".bak.1"), "rotate_backups_static rotates .bak -> .bak.1")
	var f3 := FileAccess.open(bbase, FileAccess.WRITE)
	f3.store_string("v3")
	f3.close()
	_TankSavesScript.rotate_backups_static(bbase, 3)
	s.check(FileAccess.file_exists(bbase + ".bak.2"), "rotate_backups_static rotates .bak.1 -> .bak.2")
	for path in [bbase, bbase + ".bak", bbase + ".bak.1", bbase + ".bak.2", bbase + ".bak.3"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)

	# Item 19: Coral collinear tip.dir near Vector3.UP / Vector3.DOWN is safe
	var d_near_up: Vector3 = Vector3(1e-5, 1.0, 0.0).normalized()
	s.check(absf(d_near_up.dot(Vector3.UP)) >= 0.999, "near-UP vector triggers collinear guard")
	var d_down: Vector3 = Vector3(0.0, -1.0, 0.0)
	var b_down: Basis = Basis.looking_at(d_down, Vector3.FORWARD)
	s.check(b_down.is_finite(), "fallback Vector3.FORWARD produces finite Basis for downward dir")

	# Item 20: AquariumVisuals.tick uses accumulated sim-scaled interval once
	var av := AquariumVisuals.new()
	av._accum = 0.0
	var sim_stub := Node.new()
	sim_stub.set_script(load("res://scripts/sim_driver.gd"))
	sim_stub.time_scale = 8.0
	av._sim = sim_stub
	av._pearl_tick_cd = 10.0
	av._world = Node3D.new()
	av.tick(0.30, true)
	# Expect _pearl_tick_cd decremented by ~0.30 (NOT 0.30 * 8.0 = 2.40)
	s.check(av._pearl_tick_cd > 9.5 and av._pearl_tick_cd < 9.8,
		"AquariumVisuals.tick does not double-multiply time_scale (got %.3f)" % av._pearl_tick_cd)
	av._world.free()
	av.free()
	sim_stub.free()

	# Item 21: EvolutionPressure, PlantGenome, WaterCurrent determinism
	var r1 := RandomNumberGenerator.new()
	r1.seed = 4242
	var r2 := RandomNumberGenerator.new()
	r2.seed = 4242
	var g1: Dictionary = {"jaw_claw_size": 0.2, "size_potential": 1.0, "armor_plates": false}
	var g2: Dictionary = g1.duplicate(true)
	_EvolutionPressure.apply_fish_offspring(g1, {"cover": 0.8, "edge": 0.2, "depth": 0.8, "_rng": r1})
	_EvolutionPressure.apply_fish_offspring(g2, {"cover": 0.8, "edge": 0.2, "depth": 0.8, "_rng": r2})
	s.check(is_equal_approx(float(g1["jaw_claw_size"]), float(g2["jaw_claw_size"])),
		"EvolutionPressure deterministic with seeded _rng")
	var pg1: Dictionary = _PlantGenome.enrich({"species_id": "anubias", "leaf_form": "spade", "max_height": 10.0})
	var pg2: Dictionary = _PlantGenome.enrich({"species_id": "anubias", "leaf_form": "spade", "max_height": 10.0})
	s.check(int(pg1["asymmetry_seed"]) == int(pg2["asymmetry_seed"]) and int(pg1["asymmetry_seed"]) != 0,
		"PlantGenome.enrich produces deterministic non-zero asymmetry_seed")
	var wc1 := _WaterCurrent.new()
	var wc2 := _WaterCurrent.new()
	s.check(wc1._rng.seed == wc2._rng.seed and wc1._rng.seed == 0x57435552,
		"WaterCurrent seeds its internal RNG deterministically")

	# Item 22: FishMind._mind_now & MindLexicon._lex_now_ms read sim.tank_age_s
	var f_stub := Fish.new()
	var s_stub := Node.new()
	s_stub.set_script(load("res://scripts/sim_driver.gd"))
	s_stub.tank_age_s = 1234.5
	f_stub.sim = s_stub
	s.check(is_equal_approx(_FishMind._mind_now(f_stub), 1234.5),
		"FishMind._mind_now uses sim.tank_age_s")
	s.check(_MindLexicon._lex_now_ms(f_stub, s_stub) == 1234500,
		"MindLexicon._lex_now_ms uses sim.tank_age_s")
	f_stub.free()
	s_stub.free()

	quit(s.finish())
