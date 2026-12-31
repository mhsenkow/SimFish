extends SceneTree

const SnailScript := preload("res://scripts/snail.gd")

class Tank extends Node3D:
	var biofilm: float = 0.0
	func boost_biofilm(value: float) -> void:
		biofilm += value

	func clamp_xyz_in_tank(pos: Vector3, _margin: float, _radius: float) -> Vector3:
		return pos.clamp(Vector3(-10, 0, -10), Vector3(10, 6, 10))

class Hunter extends Node3D:
	var snail_predator := true

class FeedingSim extends Node:
	var waste: Array = []
	var fish: Array = []
	var snail_predator_count := 0
	var time_scale := 1.0
	var pellet_count := 0
	var water_chemistry: Variant = null
	var substrate: Variant = null

	func daylight() -> float:
		return 1.0

	func _spawn_waste(_pos: Vector3, _amount: float, kind: int) -> void:
		if kind == WasteParticle.KIND_SNAIL:
			pellet_count += 1


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("snail_feeding")
	var tank := Tank.new()
	root.add_child(tank)
	var sim := FeedingSim.new()
	sim.name = "SimDriver"
	tank.add_child(sim)
	var colony := Node3D.new()
	colony.position = Vector3(5, 0, 0)
	tank.add_child(colony)
	var snail := SnailScript.new()
	snail.wall_normal = Vector3.UP
	snail.wall_min = Vector3(-10, 0, -10)
	snail.wall_max = Vector3(10, 6, 10)
	snail.hunger = 0.9
	colony.add_child(snail)
	var pellet := WasteParticle.new()
	colony.add_child(pellet)
	pellet.kind = WasteParticle.KIND_SNAIL
	pellet.nutrient_value = 0.04
	sim.waste.append(pellet)
	snail._check_waste_nearby(Vector3.RIGHT, Vector3.BACK, 0.3)
	t.approx(snail.hunger, 0.9, "snail pellets cannot sustain an endless meal")
	t.equals(sim.pellet_count, 0, "no replacement pellet from a pellet")
	var wafer := WasteParticle.new()
	colony.add_child(wafer)
	wafer.kind = WasteParticle.KIND_FOOD
	wafer.food_subtype = WasteParticle.FOOD_SUB_WAFER
	wafer.nutrient_value = 0.55
	wafer.position.x = 0.1
	sim.waste.append(wafer)
	snail._eating_pulse_remaining = 0.0
	snail._check_waste_nearby(Vector3.RIGHT, Vector3.BACK, 0.3)
	t.check(sim.waste.has(wafer) and wafer.nutrient_value < 0.55, "one bite leaves a smaller shared wafer")
	t.check(snail.hunger < 0.9, "wafer feeds the snail")
	t.approx(tank.biofilm, 0.55 - wafer.nutrient_value, "only the rasped portion feeds biofilm")
	t.equals(sim.pellet_count, 1, "one pellet for one meal")
	for i in 5:
		if not sim.waste.has(wafer):
			break
		snail.hunger = 0.9
		snail._eating_pulse_remaining = 0.0
		snail._check_waste_nearby(Vector3.RIGHT, Vector3.BACK, 0.3)
	t.check(not sim.waste.has(wafer), "last bite consumes the spent wafer")
	t.approx(tank.biofilm, 0.55, "partial bites credit the whole wafer once")
	var hunter := Hunter.new()
	tank.add_child(hunter)
	sim.fish.append(hunter)
	sim.snail_predator_count = 1
	snail._check_predator_threat(0.3)
	t.check(not snail._clamped, "distant predator with same local coordinates is harmless")
	hunter.global_position = snail.global_position + Vector3.RIGHT * 0.3
	snail._check_predator_threat(0.3)
	t.check(snail._clamped, "near predator under a different parent triggers clamp")
	sim.time_scale = 0.0
	var age := snail.age
	snail._process(0.1)
	t.approx(snail.age, age, "pause holds snail clock")
	sim.time_scale = 16.0
	snail._process(1.0 / 30.0)
	t.approx(snail.age, age + 16.0 / 30.0, "fast-forward retains the full simulated frame")
	tank.free()
	quit(t.finish())
