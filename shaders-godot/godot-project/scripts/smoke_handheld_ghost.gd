extends SceneTree

# BEAUTY_2000 0558 — handheld duotone can trail the previous frame.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_handheld_ghost")
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(shader.contains("uniform float ghost_mix"), "the trail mix defaults off")
	t.check(shader.contains("ghost_mix > 0.001"), "the trail samples only when asked")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("== \"handheld\""), "only the handheld ramp trails")
	t.check(main.contains("0.3 if _ghost_tex"), "the trail keeps thirty percent of the last frame")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion turns the trail off")
	quit(t.finish())
