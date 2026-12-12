extends SceneTree

# PA-D03 / NATURALISM #647 — Anubias lateral eyes → branch apex → daughter /
# player split. Builds on PA-B04/B05 rhizome substrate.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_rhizome_division")
	var world := _make_world()
	root.add_child(world)
	var plants: Node3D = world.get_node("Plants") as Node3D

	# ---- Clonal config uses REPRO_RHIZOME for epi -----------------------
	var anu: Plant = _make(plants, {
		"species_id": "anubias_nana",
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"max_height": 12,
		"asymmetry_seed": 4242,
	})
	t.equals(String(anu.species_id), "anubias_nana", "parent keeps species_id after init")
	t.check(anu.is_epiphyte, "parent is_epiphyte after init")
	var cfg: Dictionary = anu.get_clonal_daughter_config()
	t.equals(String(cfg.get("repro_mode", "")), PlantGenome.REPRO_RHIZOME,
		"epi clonal daughter uses REPRO_RHIZOME")
	t.check(bool(cfg.get("is_epiphyte", false)), "daughter config keeps is_epiphyte")
	t.equals(String(cfg.get("species_id", "")), "anubias_nana",
		"daughter config keeps species_id")

	# ---- Forced eye wake → branch with own apex ------------------------
	t.check(anu._rhizome_segments >= Plant.RHIZOME_EYE_WAKE_MIN_NODES,
		"holdfast built enough nodes for eye wake (%d)" % anu._rhizome_segments)
	var bi: int = anu.wake_rhizome_eye(-1)
	t.check(bi >= 0, "forced wake created a side branch")
	t.equals(anu._rhizome_branches.size(), 1, "one active branch after wake")
	var br: Dictionary = anu._rhizome_branches[bi]
	t.equals(int(br.get("eye_state", -1)), Plant.RhizomeEye.BRANCH_APEX,
		"branch eye_state is BRANCH_APEX")
	t.check(int(br.get("segments", 0)) >= 1, "branch has its own apex segment")
	var origin: int = int(br.get("origin", -1))
	t.check(origin >= 1 and origin < anu._rhizome_attach_points.size() - 1,
		"eye origin is a mid-runner node")
	t.equals(int(anu._rhizome_eye_state[origin]), Plant.RhizomeEye.BRANCH_APEX,
		"main-runner eye marked BRANCH_APEX")

	# ---- Grow branch to daughter maturity + autonomous separate --------
	var before_kids: int = plants.get_child_count()
	while int(br.get("leaf_count", 0)) < Plant.RHIZOME_DAUGHTER_MIN_LEAVES \
			or int(br.get("segments", 0)) < Plant.RHIZOME_DAUGHTER_MIN_SEGMENTS:
		t.check(anu._extend_rhizome_branch(bi), "branch extends toward maturity")
		br = anu._rhizome_branches[bi]
	var daughter: Node = anu._try_separate_rhizome_daughter(bi)
	t.check(daughter != null and is_instance_valid(daughter),
		"mature branch spawns a daughter plant")
	t.check(plants.get_child_count() > before_kids,
		"plants_root gained a daughter instance")
	if daughter is Plant:
		var kid: Plant = daughter as Plant
		t.check(kid.is_epiphyte, "daughter is_epiphyte")
		t.equals(kid.generation, anu.generation + 1, "daughter generation+1")
		t.equals(String(kid.species_id), "anubias_nana", "daughter keeps species_id")
	br = anu._rhizome_branches[bi]
	t.equals(int(br.get("eye_state", -1)), Plant.RhizomeEye.SEPARATED,
		"branch marked SEPARATED after production")

	# ---- Save / load restores a living branch --------------------------
	var anu2: Plant = _make(plants, {
		"species_id": "anubias_nana",
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"max_height": 12,
		"asymmetry_seed": 77,
	})
	var bi2: int = anu2.wake_rhizome_eye(2)
	t.check(bi2 >= 0, "wake at node 2")
	anu2._extend_rhizome_branch(bi2)
	anu2._extend_rhizome_branch(bi2)
	var save: Dictionary = anu2.to_save_dict()
	t.check(save.has("_rhizome_branches"), "save carries _rhizome_branches")
	t.check(save.has("_rhizome_eye_state"), "save carries _rhizome_eye_state")
	var restored: Plant = PlantScript.new()
	plants.add_child(restored)
	restored.global_position = anu2.global_position + Vector3(0.5, 0.0, 0.0)
	# Mirror cold-load path: init via apply_save_dict.
	restored.apply_save_dict(save)
	t.check(restored._rhizome_branches.size() >= 1,
		"reload restores branch list (%d)" % restored._rhizome_branches.size())
	var rbr: Dictionary = restored._rhizome_branches[0]
	t.check(int(rbr.get("segments", 0)) >= 2,
		"restored branch keeps segment census")
	t.equals(int(rbr.get("eye_state", -1)), Plant.RhizomeEye.BRANCH_APEX,
		"restored branch still BRANCH_APEX")

	# ---- Player split tool ---------------------------------------------
	var anu3: Plant = _make(plants, {
		"species_id": "anubias_barteri",
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"max_height": 14,
		"asymmetry_seed": 909,
		"generation": 2,
	})
	var split_node: int = mini(2, anu3._rhizome_attach_points.size() - 2)
	var before_split: int = plants.get_child_count()
	var split_kid: Node = anu3.split_rhizome_at(split_node)
	t.check(split_kid != null and is_instance_valid(split_kid),
		"player split_rhizome_at returns a daughter")
	t.check(plants.get_child_count() > before_split,
		"player split adds a plant (no orphan — new node owned)")
	if split_kid is Plant:
		t.equals((split_kid as Plant).generation, 3,
			"player-split daughter inherits generation+1")

	# ---- Bolbitis shares the division API (fern guild) -----------------
	var bol: Plant = _make(plants, {
		"species_id": "bolbitis",
		"leaf_form": "pinnate",
		"is_epiphyte": true,
		"max_height": 10,
		"asymmetry_seed": 3,
	})
	t.equals(bol._rhizome_guild(), "fern", "bolbitis is fern guild")
	var bol_bi: int = bol.wake_rhizome_eye(-1)
	t.check(bol_bi >= 0, "bolbitis can wake a rhizome eye")

	# Moss pads never fork via this rail.
	var moss: Plant = _make(plants, {
		"species_id": "java_moss",
		"leaf_form": "java_moss",
		"architecture_class": PlantGenome.ARCH_MOSS,
		"is_epiphyte": true,
		"max_height": 6,
	})
	t.check(moss.is_moss_architecture(), "java_moss resolves moss architecture")
	t.equals(moss.wake_rhizome_eye(-1), -1, "moss refuses rhizome eye wake")

	quit(t.finish())


func _make_world() -> Node3D:
	var gs := GDScript.new()
	gs.source_code = """extends Node3D
func sample_flow(_p: Vector3) -> Vector3:
	return Vector3.ZERO
func clamp_xz_in_tank(x: float, z: float, _m: float = 0.0, _y: float = NAN) -> Vector2:
	return Vector2(x, z)
func fits_plant_at(_x: float, _z: float, _radius: float, _margin: float = 0.25, _world_y: float = NAN) -> bool:
	return true
func plants_at_capacity() -> bool:
	return false
func spawn_seedling(pos: Vector3, ramp: Array, generation: int, seed_config: Dictionary) -> Node:
	var script: Script = load(\"res://scripts/plant.gd\")
	var p = script.new()
	var root_n: Node = get_node_or_null(\"Plants\")
	if root_n == null:
		return null
	root_n.add_child(p)
	p.global_position = pos
	if ramp.size() == 6:
		p.ramp_override = ramp.duplicate()
	p.generation = generation
	var cfg: Dictionary = seed_config.duplicate(true)
	cfg[\"is_epiphyte\"] = true
	cfg[\"growth_habit\"] = PlantGenome.HABIT_EPIPHYTE
	if String(cfg.get(\"species_id\", \"\")) == \"\":
		cfg[\"species_id\"] = \"anubias_nana\"
	if not bool(seed_config.get(\"no_mutate\", false)):
		var mode: String = String(seed_config.get(\"repro_mode\", PlantGenome.REPRO_RHIZOME))
		cfg = PlantGenome.mutate(cfg, mode)
		# Clonal σ must not erase identity pins.
		if String(seed_config.get(\"species_id\", \"\")) != \"\":
			cfg[\"species_id\"] = String(seed_config[\"species_id\"])
		cfg[\"is_epiphyte\"] = true
		cfg[\"growth_habit\"] = PlantGenome.HABIT_EPIPHYTE
	cfg[\"generation\"] = generation
	p.init(maxi(1, int(cfg.get(\"spawn_initial_height\", 1))), cfg)
	if cfg.has(\"generation\"):
		p.generation = int(cfg[\"generation\"])
	return p
"""
	var err: Error = gs.reload()
	var world := Node3D.new()
	world.name = "World"
	if err == OK:
		world.set_script(gs)
	var sim := Node.new()
	sim.name = "SimDriver"
	world.add_child(sim)
	var plants := Node3D.new()
	plants.name = "Plants"
	world.add_child(plants)
	return world


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(1, params)
	return p
