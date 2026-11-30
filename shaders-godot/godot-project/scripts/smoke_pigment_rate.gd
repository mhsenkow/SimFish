extends SceneTree

# BEAUTY_2000 0216 — pigment steps at 30 Hz and the shader gets that slice of time.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_rate")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	var slice := 1.0 / 30.0
	field.call("step", null, slice)
	t.check(not bool(field.get("_read_a")), "one slice takes one step")
	field.call("step", null, slice * 0.4)
	t.check(not bool(field.get("_read_a")), "a short frame waits for the next slice")
	field.call("step", null, slice * 3.0)
	t.check(bool(field.get("_read_a")), "a long frame takes whole 30 Hz steps")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("uniform float dt"), "the step shader receives dt")
	field.free()
	quit(t.finish())
