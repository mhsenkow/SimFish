extends SceneTree

# PA-D02 / Imp #44 — scissors cutting → rooted stem (Plant+skeleton).
#
# Closes: tip cut → fragment with cutting stamps → root → monopodial stem
# seedling, while the parent loses its apex and queues axillary recovery.
# Does not invent a second fragment system.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


class CuttingRootHost extends Node3D:
	var rooted: Plant = null
	var last_cfg: Dictionary = {}

	func spawn_seedling(pos: Vector3, ramp: Array, generation: int,
			seed_config: Dictionary) -> Node:
		# Mirror world.spawn_seedling mutate policy for clonal cuttings —
		# single REPRO_FRAGMENT σ, then Plant.init on the skeleton path.
		last_cfg = seed_config.duplicate(true)
		var child_cfg: Dictionary = PlantGenome.enrich(seed_config.duplicate())
		if not SaveHelpers._flag(seed_config.get("no_mutate", false), false):
			var mode: String = String(seed_config.get("repro_mode",
					PlantGenome.REPRO_FRAGMENT))
			child_cfg = PlantGenome.mutate(child_cfg, mode)
			child_cfg["generation"] = generation
		var p: Plant = PlantScript.new()
		add_child(p)
		p.global_position = pos
		p.water_surface_y = 50.0
		if ramp.size() == 6:
			p.ramp_override = ramp.duplicate()
		p.init(maxi(1, int(child_cfg.get("spawn_initial_height", 1))), child_cfg)
		p.generation = generation
		if child_cfg.has("parent_lineage"):
			p.parent_lineage = String(child_cfg["parent_lineage"])
		rooted = p
		return p


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_cutting")
	var host := Node3D.new()
	host.name = "CuttingHost"
	root.add_child(host)

	var sim := SimDriver.new()
	sim.name = "SimDriver"
	host.add_child(sim)
	var plants_root := Node3D.new()
	plants_root.name = "Plants"
	host.add_child(plants_root)
	sim.plants_root = plants_root

	var substrate := SubstrateGrid.new()
	substrate.init(4.0, 2.0, 1.0)
	sim.substrate = substrate

	var world := CuttingRootHost.new()
	world.name = "CuttingWorld"
	host.add_child(world)

	_check_cutting_config_stamps(t, plants_root)
	_check_scissors_fragment_and_apex(t, sim, plants_root)
	_check_fragment_roots_monopodial(t, sim, world, plants_root)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _library_stem(species_id: String) -> Dictionary:
	var entry: Dictionary = RealSpeciesLibrary.by_id().get(species_id, {})
	var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
	genome["species_id"] = species_id
	genome["asymmetry_seed"] = 4402
	genome["sympodial"] = true  # must be forced false on the cutting
	return genome


func _make_stem(parent: Node3D, height: int = 12) -> Plant:
	var p: Plant = PlantScript.new()
	parent.add_child(p)
	p.water_surface_y = 50.0
	p.init(height, _library_stem("rotala_hra"))
	return p


func _check_cutting_config_stamps(t: TestSupport.Suite, plants: Node3D) -> void:
	var p: Plant = _make_stem(plants, 8)
	t.check(p.uses_stem_skeleton(), "fixture uses Plant+skeleton (not BranchPlant)")
	var cfg: Dictionary = p.get_cutting_fragment_config()
	t.equals(String(cfg.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
		"cutting config repro_mode is fragment")
	t.equals(String(cfg.get("origin", "")), "fragment",
		"cutting config stamps origin=fragment")
	t.check(SaveHelpers._flag(cfg.get("from_cutting", false), false),
		"cutting config stamps from_cutting")
	t.check(not bool(cfg.get("sympodial", true)),
		"cutting config forces monopodial resume")
	t.check(not SaveHelpers._flag(cfg.get("no_mutate", false), false),
		"cutting config omits no_mutate (clonal σ via spawn_seedling)")
	t.check(int(cfg.get("parent_cut_height", -1)) >= 0,
		"cutting config records parent_cut_height")
	p.free()


func _check_scissors_fragment_and_apex(t: TestSupport.Suite, sim: SimDriver,
		plants: Node3D) -> void:
	var before: int = sim.plant_fragments.size()
	var p: Plant = _make_stem(plants, 14)
	t.check(p.sympodial, "parent starts sympodial so resume flip is visible")
	var nodes_before: int = p.skeleton.node_count()
	var snap: Dictionary = p.cut_stem_cutting(0.4)
	t.check(not snap.is_empty(), "cut_stem_cutting returns undo snapshot")
	t.check(sim.plant_fragments.size() > before,
		"scissors tip cut spawns a fragment (%d -> %d)"
			% [before, sim.plant_fragments.size()])
	var frag: PlantFragment = sim.plant_fragments.back()
	t.check(frag != null and is_instance_valid(frag), "fragment is live")
	if frag != null:
		t.equals(String(frag.genome.get("species_id", "")), "rotala_hra",
			"fragment carries parent species_id")
		t.check(SaveHelpers._flag(frag.genome.get("from_cutting", false), false),
			"fragment genome marked from_cutting")
		t.check(not bool(frag.genome.get("sympodial", true)),
			"fragment genome is monopodial for resume")
		t.equals(String(frag.genome.get("origin", "")), "fragment",
			"fragment origin is fragment")
	t.check(p.skeleton.node_count() < nodes_before,
		"parent skeleton shortens after cut (%d -> %d)"
			% [nodes_before, p.skeleton.node_count()])
	t.check(not p.skeleton.apex_present, "broken-apex: parent apex is gone")
	t.check(p._pending_axillary.size() >= 1 or p.auxin_at_node(1) == 0.0,
		"broken-apex recovery: axillary pending or polar auxin collapsed")
	t.check(p._trim_scars.size() >= 1, "cut places a callus scar on the parent")
	p.free()


func _check_fragment_roots_monopodial(t: TestSupport.Suite, sim: SimDriver,
		world: CuttingRootHost, plants: Node3D) -> void:
	var p: Plant = _make_stem(plants, 12)
	p.cut_stem_cutting(0.35)
	t.check(not sim.plant_fragments.is_empty(), "have a cutting to root")
	var frag: PlantFragment = sim.plant_fragments.back()
	# Beach the cutting on rich substrate so the nutrient gate opens.
	frag.global_position = Vector3(0.0, 0.4, 0.0)
	sim.substrate.add_at(frag.global_position, 0.5)
	t.check(sim.substrate.get_at(frag.global_position)
			>= SubstrateGrid.NUTRIENT_BASELINE + 0.06,
		"substrate is rich enough to root")
	var plants_before: int = 0
	for c in world.get_children():
		if c is Plant:
			plants_before += 1
	frag.force_try_root(sim, world)
	t.check(world.rooted != null and is_instance_valid(world.rooted),
		"force_try_root spawned a seedling")
	t.check(SaveHelpers._flag(world.last_cfg.get("from_cutting", false), false),
		"root cfg keeps from_cutting")
	t.check(not bool(world.last_cfg.get("sympodial", true)),
		"root cfg keeps monopodial")
	t.equals(String(world.last_cfg.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
		"root cfg repro_mode is fragment")
	if world.rooted != null:
		var kid: Plant = world.rooted
		t.equals(String(kid.species_id), "rotala_hra",
			"rooted seedling keeps species_id")
		t.check(kid.uses_stem_skeleton(),
			"rooted seedling uses Plant+skeleton path")
		t.check(not kid.sympodial,
			"rooted seedling resumes monopodial")
		t.equals(kid.repro_mode, PlantGenome.REPRO_FRAGMENT,
			"rooted seedling repro_mode is fragment")
		t.check(kid.skeleton != null and kid.skeleton.apex_present,
			"rooted stem has a live apex to grow from")
		# One growth tick must advance the new monopodial tip.
		var nodes0: int = kid.skeleton.node_count()
		var grew: bool = kid._grow_one()
		t.check(grew, "rooted stem can grow after establish")
		t.check(kid.skeleton.node_count() >= nodes0,
			"monopodial resume keeps or extends the skeleton")
		var plants_after: int = 0
		for c2 in world.get_children():
			if c2 is Plant:
				plants_after += 1
		t.check(plants_after > plants_before, "world gained a rooted plant")
		kid.free()
	p.free()
