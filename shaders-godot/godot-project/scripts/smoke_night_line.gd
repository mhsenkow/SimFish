extends SceneTree

# BEAUTY_2000 0548 — a bright fish can wear a glow line at night.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_night_line")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("glow_edge"), "night can draw a glow line")
	t.check(src.contains("outline_haze"), "haze can soften a line")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("depth_fog_band_count"), "depth bands are a setting")
	t.check(world_src.contains("beam_posterize"), "ray bands are a setting")
	quit(t.finish())
