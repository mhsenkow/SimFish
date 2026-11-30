extends SceneTree

# BEAUTY_2000 0513 — water, bed and room can keep their own dither.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_dither_regions")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("dither_pattern_water"), "water can pick a pattern")
	t.check(src.contains("dither_pattern_substrate"), "the bed can pick a pattern")
	t.check(src.contains("dither_pattern_room"), "the room can pick a pattern")
	t.check(src.contains("dither_angle"), "line patterns can turn")
	t.check(src.contains("dither_flow"), "water dither can follow the current")
	t.check(src.contains("int pat = dither_pattern"), "the picture pattern stays the default")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("DitherChip"), "the pattern has a small sample")
	quit(t.finish())
