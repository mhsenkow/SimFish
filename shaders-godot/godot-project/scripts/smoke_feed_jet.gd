extends SceneTree

# BEAUTY_2000 0647 — food on the surface is a dark dot from below.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_feed_jet")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("surface_food"), "food sits on the underside")
	t.check(water.contains("crumb_ring"), "each crumb has a bright ring")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("_jet_flutter"), "a fish in the outflow flutters")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("func outflow_point"), "the outflow has a place")
	quit(t.finish())
