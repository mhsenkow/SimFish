extends SceneTree

# BEAUTY_2000 0249 — night pigment is dimmer and indigo, except a lifted stamp.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_night")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("mix(1.0, 0.6, night * (1.0 - emissive))"),
		"night multiplies pigment gain by 0.6")
	t.check(shader.contains("vec3 indigo = vec3(0.20, 0.16, 0.48)"),
		"night pigment shifts toward indigo")
	t.check(shader.contains("night * 0.35 * (1.0 - emissive)"),
		"a lifted emissive stamp stays bright")
	quit(t.finish())
