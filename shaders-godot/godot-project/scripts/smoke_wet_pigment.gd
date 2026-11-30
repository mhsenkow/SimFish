extends SceneTree

# BEAUTY_2000 0244 — fresh pigment widens the wet-edge blur by up to 2 px.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_wet_pigment")
	var shader: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(shader.contains("1.0 + 2.0 * clamp(texture(pigment_tex, UV).a, 0.0, 1.0)"),
		"wet pigment adds up to 2 px of blur")
	t.check(shader.contains("mix(density, -log(max(wet_blur, vec3(0.02))), soft * 0.35)"),
		"the soft interior uses that wider sample")
	quit(t.finish())
