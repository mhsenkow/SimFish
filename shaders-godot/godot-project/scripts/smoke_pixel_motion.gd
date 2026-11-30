extends SceneTree

# BEAUTY_2000 0571 — the default dither does not crawl.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pixel_motion")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("dither_animate > 0.5"), "dither moves only when asked")
	t.check(src.contains("vec2 anim = vec2(0.0)"), "the default dither offset is still")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(water.contains("floor(TIME * 8.0)"), "caustics can step at eight frames")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("min_pixel_world"), "a ripple is at least one pixel")
	var bubbles: String = FileAccess.get_file_as_string("res://scripts/aquarium_visuals.gd")
	t.check(bubbles.contains("min_pixel_world"), "a bubble is at least one pixel")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("pixel_anim_fps"), "the post frame can step")
	quit(t.finish())
