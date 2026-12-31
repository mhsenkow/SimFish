extends SceneTree

# PLANT_SYSTEMS_50 #20 — calm mature plants coarsen work without losing elapsed
# time, and explicit biological/environmental dirtiness wakes them immediately.

const PlantScript := preload("res://scripts/plant.gd")


class FlowPlant extends Plant:
	func _get_flow_bias() -> float:
		return -0.25


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_static_sleep")
	var substrate := SubstrateGrid.new()
	substrate.init(4.0, 2.0, 1.0)
	var host := Node3D.new()
	root.add_child(host)
	host.add_child(substrate)
	var plant: Plant = PlantScript.new()
	host.add_child(plant)
	plant.init(1, {"leaf_form": "column", "max_height": 1,
		"uses_flowering": false})
	plant.life_phase = Plant.LifePhase.VEGETATIVE
	plant.health = 1.0
	plant._health_smooth = 1.0

	var settle_steps: int = 0
	while not plant._static_sleeping and settle_steps < 20:
		plant.tick_sleep_aware(0.5, substrate)
		settle_steps += 1
	t.check(plant._static_sleeping, "stable mature plant enters sleep")
	var age_before: float = plant.plant_age_s
	for i in 3:
		plant.tick_sleep_aware(0.2, substrate)
	t.check(is_equal_approx(plant.plant_age_s, age_before),
		"sub-coarse sleeping ticks skip full state work")
	t.check(is_equal_approx(plant._static_sleep_accum_s, 0.6),
		"sleeping dt accumulates exactly")

	plant.current_height = 0
	plant.wake_plant("growth")
	plant.tick_sleep_aware(0.1, substrate)
	t.check(not plant._static_sleeping, "growth dirtiness wakes plant")
	t.check(is_equal_approx(plant.plant_age_s, age_before + 0.7),
		"wake integrates all accumulated dt exactly once")

	plant.free()
	for step in [0.25, 2.0]:
		var stem := FlowPlant.new()
		host.add_child(stem)
		stem.init(1, {"leaf_form": "column", "max_height": 20, "uses_flowering": false})
		for _i in int(20.0 / step):
			stem.tick(step, substrate)
		t.equals(stem.max_height, 19, "sustained flow gradually reduces the cap at dt=%s" % step)
		stem.free()

	var dwarf := FlowPlant.new()
	host.add_child(dwarf)
	dwarf.init(1, {"leaf_form": "column", "max_height": 1, "uses_flowering": false})
	for _i in 10:
		dwarf.tick_sleep_aware(1.0, substrate)
	t.equals(dwarf.max_height, 1, "strong flow cannot make a dwarf taller")
	t.approx(dwarf._emersed_remaining, Plant.EMERSED_DURATION_S - dwarf.plant_age_s,
		"mature plants acclimate during elapsed sleeping ticks")
	dwarf.free()
	host.free()
	await process_frame
	quit(t.finish())
