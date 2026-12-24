extends SceneTree

const CanopyDensityBuilder := preload("res://scripts/canopy_density.gd")

func _initialize() -> void:
	var failed: Array[String] = []
	var plant := Plant.new()
	root.add_child(plant)
	plant.current_height = 12
	await process_frame
	var image: Image = CanopyDensityBuilder.build([plant], 7.5, 3.5)
	TestSupport.check(failed, image.get_width() == 16 and image.get_height() == 8,
		"canopy input stays low resolution")
	var occupied: bool = false
	for y in image.get_height():
		for x in image.get_width():
			occupied = occupied or image.get_pixel(x, y).r > 0.0
	TestSupport.check(failed, occupied, "living crown contributes density")
	var source := FileAccess.get_file_as_string("res://scripts/world.gd")
	var builder := FileAccess.get_file_as_string("res://scripts/canopy_density.gd")
	TestSupport.check(failed, builder.contains("PLANT_CAP: int = 128"),
		"canopy scan is capped")
	# Plants are rescanned about once a second; between scans only the small map
	# is eased, so the shade glides instead of stepping.
	var world: Dictionary = (load("res://scripts/world.gd") as Script).get_script_constant_map()
	TestSupport.check(failed, int(world["_CANOPY_PLANT_INTERVAL_MS"]) >= 1000
			and source.contains("_canopy_plants_next_ms = now_ms + _CANOPY_PLANT_INTERVAL_MS"),
		"the plant scan stays coarse")
	TestSupport.check(failed, int(world["_CANOPY_TICK_MS"]) >= 90
			and source.contains("_canopy_density_next_ms = now_ms + _CANOPY_TICK_MS"),
		"the map eases at about ten steps a second, not every frame")
	TestSupport.check(failed, source.contains("shader_perf_tier() < 2"),
		"lowest tier disables canopy attenuation")
	plant.queue_free()
	quit(TestSupport.report("smoke_plant_visual_11", failed))
