extends SceneTree

# Regression: Plant._refresh_tropism must call SimGate.sample_flow on World,
# not on the Plants container Node3D (get_parent).


class WorldStub extends Node3D:
	var last_flow_pos: Vector3 = Vector3.INF
	var sample_calls: int = 0


	func sample_flow(pos: Vector3) -> Vector3:
		last_flow_pos = pos
		sample_calls += 1
		return Vector3(0.2, 0.0, -0.1)


	func clamp_xz_in_tank(x: float, z: float, _m: float = 0.0, _y: float = 0.0) -> Vector2:
		return Vector2(x, z)


class SimStub extends Node:
	func world_node() -> Node:
		return get_parent()


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_plant_tropism_world")
	SimGate.reset_reports()

	var world := WorldStub.new()
	world.name = "World"
	root.add_child(world)
	var sim := SimStub.new()
	sim.name = "SimDriver"
	world.add_child(sim)
	var plants_root := Node3D.new()
	plants_root.name = "Plants"
	world.add_child(plants_root)

	var plant := Plant.new()
	plants_root.add_child(plant)
	plant._sim_driver_ref = sim
	plant.global_position = Vector3(1.0, 2.0, 3.0)
	plant._world_pos = Vector3(1.0, 2.0, 3.0)

	# The bug: get_parent() == Plants (Node3D) → SimGate reports broken contract.
	plant._refresh_tropism()

	t.check(plant.get_parent() == plants_root, "plant remains under Plants container")
	t.check(plant._world_node() == world, "_world_node resolves World, not Plants")
	t.equals(world.sample_calls, 1, "tropism refresh sampled flow once on World")
	t.check(
		is_equal_approx(world.last_flow_pos.x, 1.0)
			and is_equal_approx(world.last_flow_pos.z, 3.0),
		"flow sample used plant world position",
	)
	t.check(not SimGate._reported.has("Node3D.sample_flow"),
		"SimGate did not report a broken Node3D.sample_flow contract")

	# Contrasting control: calling with Plants directly still trips the gate.
	SimGate.reset_reports()
	var _ignored: Vector3 = SimGate.sample_flow(plants_root, Vector3.ZERO)
	t.check(SimGate._reported.has("Node3D.sample_flow"),
		"control: bare Plants Node3D still trips the contract gate")

	plants_root.queue_free()
	await process_frame
	quit(t.finish())
