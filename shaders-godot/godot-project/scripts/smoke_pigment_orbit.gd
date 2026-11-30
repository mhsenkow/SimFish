extends SceneTree

# BEAUTY_2000 0232 — a large camera orbit fades screen-space pigment.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_orbit")
	var shader: String = FileAccess.get_file_as_string("res://shaders/pigment_step.gdshader")
	t.check(shader.contains("1.0 - clamp(orbit_rate * orbit_fade, 0.0, 0.5)"),
		"density fades with the orbit, and never by more than half a step")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	var view := SubViewport.new()
	view.size = Vector2i(128, 72)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.current = true
	view.add_child(cam)
	await process_frame
	var centre := Vector3(0.0, 3.2, 0.0)
	cam.global_position = Vector3(0.0, 3.2, 8.0)
	cam.look_at(centre)
	field.call("note_camera", cam, centre)
	t.approx(float(field.call("orbit_rate")), 0.0, "the first view does not fade", 0.0001)
	cam.rotate_y(0.45)
	field.call("note_camera", cam, centre)
	var swung := float(field.call("orbit_rate"))
	t.check(swung > 0.3, "yaw change becomes the orbit rate")
	field.call("step", null, 1.0 / 30.0)
	var mat := _step_material(field)
	t.check(mat != null, "the step received the orbit")
	if mat != null:
		t.approx(float(mat.get_shader_parameter("orbit_rate")), swung, "the slice fades by that rate", 0.0001)
	t.approx(float(field.call("orbit_rate")), 0.0, "the rate is spent by the step", 0.0001)
	field.call("note_camera", cam, centre)
	t.approx(float(field.call("orbit_rate")), 0.0, "a still camera does not fade", 0.001)
	field.free()
	view.free()
	quit(t.finish())


func _step_material(field: Node) -> ShaderMaterial:
	var read_a := bool(field.get("_read_a"))
	var which := "PigmentA" if read_a else "PigmentB"
	var view := field.get_node_or_null(which) as SubViewport
	if view == null or view.get_child_count() == 0:
		return null
	var rect := view.get_child(0) as CanvasItem
	if rect == null:
		return null
	return rect.material as ShaderMaterial
