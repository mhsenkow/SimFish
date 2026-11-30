extends SceneTree

# BEAUTY_2000 0217 — a new tank clears the pigment and warms it for a second.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_prewarm")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	field.call("clear")
	t.equals(int(field.get("_pending_clear")), 2, "clear wipes both buffers")
	field.call("prewarm", 1.0, null)
	t.equals(int(field.get("_pending_clear")), 0, "prewarm finishes the wipe")
	t.check(bool(field.get("_read_a")), "one second is an even number of steps")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("clear_buf"), "a step can write clear water")
	field.free()
	quit(t.finish())
