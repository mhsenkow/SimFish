extends SceneTree

# BEAUTY_2000 0225 — heavy pigment sinks, and a positive stamp rise lifts a plume.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_settle")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float settle = 0.035"), "heavy pigment has a downward drift")
	t.check(shader.contains("1.0 - 2.0 * buoy"), "warm pigment can rise")
	t.check(shader.contains("-rise * settle"), "a stamp's rise sign lifts or drops it")
	quit(t.finish())
