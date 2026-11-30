extends SceneTree

# BEAUTY_2000 0539 — chunky is one click.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_chunky_hibit")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("192") and panel.contains("chunky_16"), "chunky is 192 by 108")
	t.check(panel.contains("palette_limit = 16"), "chunky keeps sixteen colours")
	t.check(panel.contains("outline_strength = 0.5"), "chunky uses a stronger line")
	t.check(panel.contains("dither_strength = 0.4"), "chunky uses a quieter dither")
	t.check(panel.contains("640") and panel.contains("hibit"), "hi-bit is 640 by 360")
	t.check(panel.contains("palette_limit = 48"), "hi-bit keeps the full palette")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("outline_exterior"), "an outline can stay on the outside of a fish")
	quit(t.finish())
