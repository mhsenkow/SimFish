extends SceneTree

# Exercise the same builder and save dictionaries used by a live tank, without
# starting World's procedural build or touching an active slot.
class Tank extends Node3D:
	var builder: Node3D
	var WATER_HEIGHT: float = 4.9
	func _build_snail_body(sn: Node3D) -> void:
		builder.call("_build_snail_body", sn)

	func clamp_xyz_in_tank(pos: Vector3, _margin: float, _radius: float) -> Vector3:
		return pos.clamp(Vector3(-3, 0, -3), Vector3(3, 5, 3))

	func column_surface_y(x: float, _z: float) -> float:
		return 1.0 + x * 0.1

	func _make_sim() -> SimDriver:
		var sim := SimDriver.new()
		sim.name = "SimDriver"
		add_child(sim)
		sim.set_process(false)
		sim.snails_root = Node3D.new()
		sim.snails_root.name = "Snails"
		add_child(sim.snails_root)
		return sim


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("snail_colony")
	var tank := Tank.new()
	root.add_child(tank)
	tank.builder = load("res://scripts/world.gd").new()
	var sim := tank._make_sim()
	var adult := preload("res://scripts/snail.gd").new()
	adult.snail_name = "Sorrel"
	adult.shell_shape = "ramshorn"
	adult.parent_lineage = "Blue"
	adult._parent_keys = ["family"]
	adult.wall_normal = Vector3.UP
	adult.wall_min = Vector3(-3, 0, -3)
	adult.wall_max = Vector3(3, 5, 3)
	sim.snails_root.add_child(adult)
	var egg := preload("res://scripts/snail_egg.gd").new()
	egg.wall_normal = Vector3.RIGHT
	egg.wall_min = adult.wall_min
	egg.wall_max = adult.wall_max
	egg.inherited_parent_lineage = adult.snail_name
	egg.inherited_parent_keys = ["hatch"]
	egg.inherited_shell_shape = "ramshorn"
	egg.clutch_morph = "disc"
	egg.clutch_scale = 0.55
	egg._age = 59.0
	sim.snails_root.add_child(egg)
	var trumpet := preload("res://scripts/trumpet_snail.gd").new()
	trumpet.striped = true
	sim.snails_root.add_child(trumpet)
	trumpet.sim = sim
	trumpet.position = Vector3(9, 0, -5)
	trumpet._depth = 0.14
	trumpet.reclamp_to_footprint()
	t.check(trumpet.position.is_equal_approx(Vector3(3, 1.16, -3)), "burrow follows a sloping floor inside the boundary")
	sim.substrate = SubstrateGrid.new()
	sim.add_child(sim.substrate)
	sim.substrate.init(4.0, 4.0)
	var nutrients := sim.substrate.get_at(trumpet.position)
	var oxygen := sim.substrate.get_root_oxygen_at(trumpet.position)
	sim.time_scale = 1.0
	trumpet._process(0.5)
	t.check(sim.substrate.get_root_oxygen_at(trumpet.position) > oxygen, "burrowing oxygenates substrate")
	t.approx(sim.substrate.get_at(trumpet.position), nutrients, "burrowing creates no fertilizer")
	var depth := trumpet._depth
	t.equals(sim.living_creatures().size(), 1, "burrowers and clutches stay off the resident roster")
	t.equals(sim.query_snails_in_radius(Vector3.ZERO, 10.0, false).size(), 1, "spatial grid contains only resident snails")
	var snapshot := SaveRepair.sanitize(JSON.parse_string(JSON.stringify(SaveHelpers.sanitize_for_json(sim.save_state()))))
	t.equals(snapshot.snails.size(), 1, "one adult saved")
	t.equals(snapshot.trumpet_snails.size(), 1, "burrower saved separately")
	sim.snails_root.free()
	sim.free()
	sim = tank._make_sim()
	sim.load_state(snapshot)
	var colony := sim.snails_root
	t.equals(colony.get_child_count(), 3, "mixed colony restored exactly once")
	var resident: Node = sim.living_creatures()[0]
	t.check(resident.has_node("Body"), "restored snail has a visible body")
	t.equals(resident.snail_name, "Sorrel", "name survives")
	t.equals(resident.parent_lineage, "Blue", "lineage survives")
	t.equals(resident._parent_keys, ["family"], "ancestry survives")
	var clutch: Node = null
	for child in colony.get_children():
		if child.is_in_group("trumpet_snails"):
			t.approx(child._depth, depth, "burrow depth survives")
			t.check(child.striped and child.sim == sim, "burrower preserves appearance and sim binding")
		elif child.has_method("_hatch"):
			clutch = child
	t.check(clutch != null, "clutch survives")
	if clutch != null:
		t.equals(clutch.get_child_count(), 6, "disc clutch built from restored traits")
		t.check(clutch.basis.y.is_equal_approx(Vector3.RIGHT), "egg disc follows glass")
		sim.time_scale = 0.0
		clutch._process(2.0)
		t.approx(clutch._age, 59.0, "incubation pauses")
		sim.time_scale = 1.0
		clutch._process(2.0)
		clutch._process(2.0)
		var newborn: Node = colony.get_child(-1)
		t.check(newborn.get("is_baby") == true and newborn.has_node("Body"), "hatchling rendered")
		t.approx(newborn.scale.x, 0.5, "hatchling starts at baby scale")
		t.equals(newborn.get("parent_lineage"), "Sorrel", "clutch transfers lineage")
		t.equals(newborn.get("_parent_keys"), ["hatch"], "clutch transfers parent keys")
		var after := sim.save_state()
		t.equals(after.snail_eggs.size(), 0, "spent sac never saved")
		t.equals(after.snails.size(), 2, "one hatchling even before queued deletion")
	for i in 14:
		resident._lay_nerite_static_clutch()
	t.equals(resident._count_snails(), 2, "empty sacs, burrowers and nerite marks cannot block breeding")
	var live_marks := 0
	for mark in get_nodes_in_group("nerite_marks"):
		if not mark.is_queued_for_deletion():
			live_marks += 1
	t.equals(live_marks, 12, "oldest inert clutches retire")
	var apple := sim._spawn_snail_egg_from_dict({"inherited_shell_shape": "apple", "pos": [1, 3, 0]})
	apple.reclamp_to_footprint()
	t.approx(apple.global_position.y, 5.01, "apple clutch stays above the water after restore")
	t.equals(resident._count_snails(), 3, "a viable clutch reserves one space")
	tank.builder.free()
	tank.free()
	quit(t.finish())
