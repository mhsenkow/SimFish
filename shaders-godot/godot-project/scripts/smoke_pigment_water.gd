extends SceneTree

# BEAUTY_2000 0226 — pigment, including new stamps, stays inside the water.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_water")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("float water = clamp(flow.a, 0.0, 1.0)"), "coverage is the water mask")
	t.check(shader.contains("strength * water"), "stamps cannot paint outside the tank")
	t.check(shader.contains("p *= water"), "each step drops pigment outside the silhouette")
	quit(t.finish())
