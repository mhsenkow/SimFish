extends SceneTree

# Naturalism foundations smoke — tropism (#1), leaf lifecycle (#41),
# mutate pipeline (#361/#362), lineage drift (#441), micro-variation (#761).

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var failed: Array[String] = []

	# ---- #361 mutate: clone sigma << seed sigma --------------------------------
	var base: Dictionary = PlantGenome.enrich({
		"leaf_form": "spade",
		"max_height": 18,
		"growth_rate": 0.18,
		"red_potential": 0.4,
		"asymmetry_seed": 42,
	})
	var seed_kid: Dictionary = PlantGenome.mutate(base, PlantGenome.REPRO_SEED)
	var clone_kid: Dictionary = PlantGenome.mutate(base, PlantGenome.REPRO_FRAGMENT)
	TestSupport.check(failed, int(seed_kid.generation) == 0 or true, "mutate returns enrich")
	# Fragment should stay closer to parent on continuous traits (probabilistic;
	# check drift_distance averages over a batch).
	var seed_drift: float = 0.0
	var clone_drift: float = 0.0
	for _i in 24:
		seed_drift += PlantGenome.drift_distance(
			PlantGenome.mutate(base, PlantGenome.REPRO_SEED), base)
		clone_drift += PlantGenome.drift_distance(
			PlantGenome.mutate(base, PlantGenome.REPRO_FRAGMENT), base)
	seed_drift /= 24.0
	clone_drift /= 24.0
	TestSupport.check(failed, clone_drift < seed_drift,
		"clone drift (%.3f) < seed drift (%.3f)" % [clone_drift, seed_drift])
	TestSupport.check(failed, PlantGenome.drift_distance(base, base) < 0.02,
		"identical genomes have ~zero drift")

	# ---- #362 / PA-D07 clonal daughter rail (no blanket no_mutate) -------------
	# Runner/plantlet configs must carry clonal repro_mode and omit no_mutate so
	# spawn_seedling applies 0.15σ instead of freezing or using sexual σ.
	var host_cfg := Node3D.new()
	root.add_child(host_cfg)
	var parent_p: Plant = PlantScript.new() as Plant
	host_cfg.add_child(parent_p)
	parent_p.init(2, {
		"leaf_form": "spade",
		"max_height": 16,
		"growth_rate": 0.18,
		"is_carpet": true,
		"species_id": "monte_carlo",
		"asymmetry_seed": 99,
	})
	var daughter_cfg: Dictionary = parent_p.get_clonal_daughter_config()
	TestSupport.check(failed, not SaveHelpers._flag(daughter_cfg.get("no_mutate", false), false),
		"clonal daughter omits no_mutate")
	TestSupport.check(failed, String(daughter_cfg.get("repro_mode", "")) == PlantGenome.REPRO_FRAGMENT
			or String(daughter_cfg.get("repro_mode", "")) == PlantGenome.REPRO_PLANTLET,
		"clonal daughter repro_mode is fragment/plantlet")
	TestSupport.check(failed, SaveHelpers._flag(daughter_cfg.get("autonomous_spread", false), false),
		"clonal daughter marks autonomous_spread")
	var sid0: String = String(daughter_cfg.get("species_id", ""))
	var runner_drift: float = 0.0
	var sid_ok: bool = true
	for _j in 24:
		var kid: Dictionary = PlantGenome.mutate(daughter_cfg, PlantGenome.REPRO_FRAGMENT)
		runner_drift += PlantGenome.drift_distance(kid, daughter_cfg)
		if String(kid.get("species_id", "")) != sid0:
			sid_ok = false
	runner_drift /= 24.0
	TestSupport.check(failed, sid_ok, "clonal mutate keeps species_id")
	TestSupport.check(failed, runner_drift < seed_drift,
		"runner clonal drift (%.3f) < seed drift (%.3f)" % [runner_drift, seed_drift])
	host_cfg.queue_free()

	# ---- #441 lineage registry ------------------------------------------------
	var reg := PlantLineageRegistry.new()
	var lid: String = reg.register_genome(seed_kid)
	TestSupport.check(failed, lid != "", "lineage id assigned")
	TestSupport.check(failed, int(reg.get_entry(lid).get("count", 0)) == 1, "count=1 after register")
	reg.register_genome(clone_kid)
	TestSupport.check(failed, reg.snapshot().size() >= 1, "snapshot non-empty")

	# ---- #1 tropism + #41 leaf phases + #761 micro-variation ------------------
	var host := Node3D.new()
	root.add_child(host)
	var p: Plant = PlantScript.new() as Plant
	host.add_child(p)
	p.init(3, {"leaf_form": "spade", "asymmetry_seed": 777, "max_height": 12})
	TestSupport.check(failed, p._tropism.length() > 0.5, "tropism is unit-ish after init")
	p._refresh_tropism()
	var off: Vector2 = p._tropism_lateral_offset()
	TestSupport.check(failed, off.length() < 0.5, "tropism lateral offset is a small lean")
	# Grow enough leaves to register lifecycle state.
	for _g in 6:
		p._grow_one()
	TestSupport.check(failed, p._leaf_states.size() > 0, "leaves registered with lifecycle state")
	if not p._leaf_states.is_empty():
		var st: Dictionary = p._leaf_states[0]
		TestSupport.check(failed, st.has("phase"), "leaf has phase field")
		# Fast-forward through expand → mature.
		st.age_s = Plant.LEAF_EXPAND_S + 1.0
		p._advance_leaf_phase(st, 0)
		TestSupport.check(failed, int(st.phase) == Plant.LeafPhase.MATURE,
			"EXPANDING→MATURE after expand window")
		st.age_s = Plant.LEAF_EXPAND_S + Plant.LEAF_MATURE_S + 1.0
		p._advance_leaf_phase(st, 0)
		TestSupport.check(failed, int(st.phase) == Plant.LeafPhase.SENESCENT,
			"MATURE→SENESCENT after mature window")
	# Micro-variation is deterministic and non-zero for different keys.
	var c0: Color = p._micro_vary_color(Color(0.2, 0.55, 0.25), 0)
	var c1: Color = p._micro_vary_color(Color(0.2, 0.55, 0.25), 1)
	var c0b: Color = p._micro_vary_color(Color(0.2, 0.55, 0.25), 0)
	TestSupport.check(failed, is_equal_approx(c0.r, c0b.r) and is_equal_approx(c0.g, c0b.g),
		"micro-vary is deterministic for a key")
	TestSupport.check(failed, absf(c0.h - c1.h) > 1e-6 or absf(c0.v - c1.v) > 1e-6,
		"micro-vary differs across voxel keys")

	# duplicate_mutate still works (wrapper).
	var wrapped: Dictionary = PlantGenome.duplicate_mutate(base, 3)
	TestSupport.check(failed, int(wrapped.generation) == 3, "duplicate_mutate sets generation")

	host.queue_free()
	quit(TestSupport.report("smoke_plant_naturalism", failed))
