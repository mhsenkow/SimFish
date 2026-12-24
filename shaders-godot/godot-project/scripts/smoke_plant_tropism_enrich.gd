extends SceneTree

# PA-C05 / Packet 25 — tropism enrich: genome weights + open-water lean.
# Does not rebuild Naturalism #1; asserts desire still unit and lean responds.


class WorldStub extends Node3D:
	var sample_calls: int = 0
	var wall_inward: Vector3 = Vector3(-1.0, 0.0, 0.0)
	var wall_clearance: float = 99.0
	var cover_here: float = 0.0
	var cover_open: float = 0.0


	func sample_flow(_pos: Vector3) -> Vector3:
		sample_calls += 1
		return Vector3.ZERO


	func clamp_xz_in_tank(x: float, z: float, _m: float = 0.0, _y: float = 0.0) -> Vector2:
		return Vector2(x, z)


	func tank_lateral_boundary_info(_p: Vector3, _margin: float = 0.25) -> Dictionary:
		return {"clearance": wall_clearance, "inward": wall_inward}


	func habitat_profile_at(pos: Vector3) -> Dictionary:
		# Open water to -X; cover at the plant when cover_here is high.
		var cover: float = cover_here
		if pos.x < -0.2:
			cover = cover_open
		elif pos.x > 0.2:
			cover = maxf(cover_here, 0.85)
		return {"cover": cover, "edge": 0.0, "depth": 0.4, "substrate_local": 0.5}


	func irradiance_at(pos: Vector3) -> float:
		# Brighter toward +X so local light bias has a gradient when used.
		return clampf(0.45 + pos.x * 0.35, 0.05, 1.4)


class SimStub extends Node:
	func world_node() -> Node:
		return get_parent()


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_plant_tropism_enrich")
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
	# Non-zero so _refresh_tropism does not fall through to global_position
	# before the node is fully staged in headless SceneTree tests.
	plant._world_pos = Vector3(0.05, 0.2, 0.05)
	plant.current_height = 8
	plant.max_height = 16

	# Defaults: enrich round-trip keeps identity weights.
	var g0: Dictionary = PlantGenome.enrich({})
	t.approx(float(g0.tropism_up_w), 1.0, "DEFAULTS tropism_up_w=1", 1e-4)
	t.approx(float(g0.tropism_light_w), 1.0, "DEFAULTS tropism_light_w=1", 1e-4)
	t.approx(float(g0.tropism_flow_w), 1.0, "DEFAULTS tropism_flow_w=1", 1e-4)
	PlantGenome.apply_to_plant(plant, {
		"leaf_form": "lance",
		"tropism_up_w": 1.0,
		"tropism_light_w": 1.0,
		"tropism_flow_w": 1.0,
	})
	plant._refresh_tropism()
	t.check(plant._tropism.length() > 0.95, "baseline tropism stays unit")
	var base_y: float = plant._tropism.y

	# High light weight → more lateral chase (lower Y when lamp is lateral).
	PlantGenome.apply_to_plant(plant, {
		"leaf_form": "lance",
		"tropism_up_w": 0.4,
		"tropism_light_w": 1.8,
		"tropism_flow_w": 0.4,
	})
	# Force a known lamp azimuth via TankConfig if present; else lean still
	# moves when local irradiance gradient pulls +X.
	var tc: Node = AppServices.tank_config()
	if tc != null and tc.get("light_yaw") != null:
		tc.light_yaw = 0.25  # sin/cos give a clear lateral component
	plant._refresh_tropism()
	t.check(plant._tropism.length() > 0.95, "weighted tropism stays unit")
	t.check(plant._tropism.y < base_y - 0.02,
		"high tropism_light_w / low up lowers upright component (%.3f < %.3f)" \
		% [plant._tropism.y, base_y])

	# Open-water lean (#13): near wall with inward -X → desire.x negative.
	PlantGenome.apply_to_plant(plant, {
		"leaf_form": "lance",
		"tropism_up_w": 1.0,
		"tropism_light_w": 0.3,
		"tropism_flow_w": 0.2,
	})
	if tc != null and tc.get("light_yaw") != null:
		tc.light_yaw = 0.0
	world.wall_clearance = 0.25
	world.wall_inward = Vector3(-1.0, 0.0, 0.0)
	world.cover_here = 0.0
	world.cover_open = 0.0
	plant._refresh_tropism()
	var wall_trop: Vector3 = plant._tropism
	t.check(wall_trop.x < -0.05,
		"near-wall lean into open water (tropism.x=%.3f)" % wall_trop.x)

	# Hardscape cover gradient: cover at origin, open toward -X.
	world.wall_clearance = 99.0
	world.cover_here = 0.9
	world.cover_open = 0.05
	plant._refresh_tropism()
	t.check(plant._tropism.x < -0.02,
		"hardscape cover leans into open water (tropism.x=%.3f)" % plant._tropism.x)

	# from_plant round-trip preserves weights.
	plant.tropism_light_w = 1.35
	var round_trip: Dictionary = PlantGenome.from_plant(plant)
	t.approx(float(round_trip.tropism_light_w), 1.35, "from_plant keeps tropism_light_w", 1e-3)

	plants_root.queue_free()
	await process_frame
	quit(t.finish())
