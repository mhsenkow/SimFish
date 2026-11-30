extends SceneTree

# BEAUTY_2000 0229 — a small unsharp term, scaled by turbulence, so eddies curl.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_vorticity")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float vorticity = 0.4"), "vorticity is a small step uniform")
	t.check(shader.contains("(p - blur) * vorticity * turb"), "unsharp follows local turbulence")
	t.check(shader.contains("vec4(-0.25), vec4(0.25)"), "the curl stays a small correction")
	quit(t.finish())
