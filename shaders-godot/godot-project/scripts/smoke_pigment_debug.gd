extends SceneTree

# BEAUTY_2000 0219 — the watercolor pass can show the pigment buffer and its wetness.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_debug")
	var look: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(look.contains("uniform float pigment_debug"), "the look has a pigment debug switch")
	t.check(look.contains("mix(vec3(board), pig.rgb, wet)"), "wetness reveals the pigment on a checkerboard")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("WALSTAD_PIGMENT_DEBUG"), "a debug flag can turn the view on")
	quit(t.finish())
