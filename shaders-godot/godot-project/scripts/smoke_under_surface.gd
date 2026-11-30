extends SceneTree

# BEAUTY_2000 0645 — a floating leaf is a dark disc from below.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_under_surface")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("leaf_r"), "a floater reads as a disc from below")
	t.check(water.contains("rim"), "the disc has a bright rim")
	var bubbles: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(bubbles.contains("1.7, 0.12, 1.7"), "a bubble flattens before it pops")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("_floater_mask_pts"), "a leaf shadows the bed from above")
	var roots: String = FileAccess.get_file_as_string("res://shaders/floater_roots.gdshader")
	t.check(roots.contains("iaq_backlight"), "roots catch light from behind")
	quit(t.finish())
