extends SceneTree

# BEAUTY_2000 0526 — a gradient prefers the runner-up on the same ramp.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ramp_snap")
	var src: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(src.contains("float(ai) / 8.0"), "palette slots are grouped into ramps of eight")
	t.check(src.contains("same_d < best2 * 1.35"), "a close neighbour on the same ramp wins")
	t.check(src.contains("BEAUTY_2000 #0526"), "the snap names why it stays on the ramp")
	quit(t.finish())
