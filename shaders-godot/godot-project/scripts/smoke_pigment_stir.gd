extends SceneTree

# BEAUTY_2000 0224 — turbulent flow feathers pigment; still water does not.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_stir")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("pigment_curl("), "the step curls the lookup")
	t.check(shader.contains("flow.b"), "turbulence scales the curl")
	t.check(shader.contains("stir * turb"), "still water adds no stir")
	quit(t.finish())
