extends SceneTree

const SHAPES: Array[String] = ["box", "cube", "hex", "triangle", "cylinder", "sphere"]


func _initialize() -> void:
	await process_frame
	var cfg := get_root().get_node_or_null("TankConfig")
	if cfg == null:
		push_error("[smoke] TankConfig autoload missing")
		quit(1)
		return
	var world_script: Script = load("res://scripts/world.gd")
	var failed: Array[String] = []
	for shape in SHAPES:
		cfg.tank_shape = shape
		var w: Node3D = world_script.new() as Node3D
		w.name = "SmokeWorld_" + shape
		root.add_child(w)
		await process_frame
		await process_frame
		if TestSupport.check(failed, w.get("terrain_grid") != null, "%s: terrain_grid null" % shape):
			TestSupport.check(failed, w.get_child_count() >= 2,
				"%s: too few children (%d)" % [shape, w.get_child_count()])
		if w.has_method("_surface_floater_capacity"):
			var cap: int = int(w.call("_surface_floater_capacity"))
			if TestSupport.check(failed, cap >= 4, "%s: floater cap too low (%d)" % [shape, cap]) \
					and shape in ["box", "cube", "hex", "triangle"]:
				# Triangle/hex footprints are smaller — scale the floor with shape multiplier.
				var min_cap: int = maxi(
					8, int(round(40.0 * WorldFloaterManager.shape_capacity_multiplier(shape))))
				TestSupport.check(failed, cap >= min_cap,
					"%s: floater cap suspiciously low (%d < %d)" % [shape, cap, min_cap])
			else:
				print_verbose("[smoke] %s floater cap=%d mult=%.2f" % [
					shape, cap, WorldFloaterManager.shape_capacity_multiplier(shape),
				])
		w.queue_free()
		await process_frame
	quit(TestSupport.report("smoke_tank_shapes", failed))
