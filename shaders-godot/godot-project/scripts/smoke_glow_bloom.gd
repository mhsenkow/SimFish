extends SceneTree

# BEAUTY_2000 0566 — selective glow has a slider.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_glow_bloom")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("Selective glow"), "selective glow is a slider")
	t.check(main_src.contains("Bloom threshold"), "bloom threshold is a slider")
	t.check(main_src.contains("Bloom strength"), "bloom strength is a slider")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("caustic_pixel"), "caustics can snap to pixels")
	t.check(water.contains("sparkle_pixels"), "wet pixels can glint for two frames")
	quit(t.finish())
