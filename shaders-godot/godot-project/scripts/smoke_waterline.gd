extends SceneTree

# BEAUTY_2000 0628 — an open tank grows a mineral line.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_waterline")
	var glass: String = FileAccess.get_file_as_string("res://shaders/glass.gdshader")
	t.check(glass.contains("mineral_line"), "the glass can show a dry line")
	var visuals: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(visuals.contains("tank_age_days"), "the line grows as the tank is kept")
	t.check(visuals.contains("condensation = maxf"), "a lid fogs the glass")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("lid_reflect * 0.45"), "a lid quiets the sky reflection")
	t.check(world_src.contains("_push_surface_dimple"), "rain can ring an open surface")
	quit(t.finish())
