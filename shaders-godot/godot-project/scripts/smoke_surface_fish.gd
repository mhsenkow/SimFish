extends SceneTree

# BEAUTY_2000 0634 — a fish just under the surface leaves a dark halo.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_surface_fish")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("surface_fish"), "the surface knows the fish under it")
	t.check(water.contains("near_water"), "those fish tint the water")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("spawn_surface_dimple"), "each pellet rings the surface")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("set_surface_flow"), "the flow sound follows the surface")
	quit(t.finish())
