extends SceneTree

# BEAUTY_2000 0237 — handheld sway is part of the pigment's camera matrix.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_handheld")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var tick := main_src.substr(main_src.find("func _tick_pigment"), 1600)
	t.check(tick.contains("handheld_offset") or tick.contains("_handheld_now()"),
		"the pigment tick reads the handheld offset")
	t.check(tick.contains("note_camera"), "that offset is fed into the reprojection")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	var view := SubViewport.new()
	view.size = Vector2i(256, 144)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.current = true
	view.add_child(cam)
	await process_frame
	var centre := Vector3(0.0, 0.0, 0.0)
	var offset := Vector3(1.2, 0.0, 0.0)
	cam.global_position = Vector3(0.0, 0.0, 8.0)
	cam.look_at(centre)
	field.call("note_camera", cam, centre)
	var old_px: Vector2 = cam.unproject_position(offset)
	var old_uv := old_px / Vector2(view.size)
	field.call("note_camera", cam, centre, Vector3.ZERO, 0.45, false)
	var swayed: Vector2 = field.call("reproject_uv", old_uv)
	t.check(swayed.distance_to(old_uv) > 0.01, "a handheld roll moves the history sample")
	field.call("note_camera", cam, centre, Vector3.ZERO, 0.45, false)
	var held: Vector2 = field.call("reproject_uv", swayed)
	t.approx(held.x, swayed.x, "the same sway leaves the sample put", 0.02)
	t.approx(held.y, swayed.y, "the same sway leaves the sample put", 0.02)
	field.free()
	view.free()
	quit(t.finish())
