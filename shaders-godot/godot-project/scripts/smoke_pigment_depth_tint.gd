extends SceneTree

# BEAUTY_2000 0246 — pigment near the substrate is darker and cooler.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_depth_tint")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	var water: String = FileAccess.get_file_as_string("res://shaders/water.gdshader")
	t.check(shader.contains("uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4"),
		"pigment uses the water absorption default")
	t.check(water.contains("uniform float depth_absorption : hint_range(0.0, 1.0) = 0.4"),
		"the water shader shares that default")
	t.check(shader.contains("smoothstep(0.42, 0.95, UV.y)"), "the ramp is vertical, stronger at the substrate")
	t.check(shader.contains("1.0 - depth_ramp * 0.72, 1.0 - depth_ramp * 0.32, 1.0"),
		"the tint drops red faster than blue")
	quit(t.finish())
