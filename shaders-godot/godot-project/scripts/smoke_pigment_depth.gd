extends SceneTree

# BEAUTY_2000 0239 — compare the centre plane with one third in from the
# front glass, and keep the reprojection that slips less on a sideways pan.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_depth")
	var src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var plane := src.substr(src.find("func _pigment_plane_point"), 400)
	t.check(plane.contains("return Vector3(0.0, mid_y, 0.0)"), "the shipped plane stays at the tank centre")
	var view := SubViewport.new()
	view.size = Vector2i(256, 144)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.current = true
	view.add_child(cam)
	await process_frame
	var mid_y := 3.2
	var half_d := 4.0
	var centre := Vector3(0.0, mid_y, 0.0)
	cam.global_position = Vector3(0.0, mid_y, 10.0)
	cam.look_at(centre)
	var toward := (cam.global_position - centre)
	toward.y = 0.0
	toward = toward.normalized()
	var front := centre + toward * (half_d / 3.0)
	var samples: Array[Vector3] = [
		front,
		centre,
		centre - toward * (half_d / 3.0),
	]
	var centre_slip := await _slip(cam, centre, samples, view.size, centre)
	cam.global_position = Vector3(0.0, mid_y, 10.0)
	cam.look_at(centre)
	var front_slip := await _slip(cam, front, samples, view.size, centre)
	print("[pigment_depth] centre_slip=%.4f front_slip=%.4f" % [centre_slip, front_slip])
	t.check(centre_slip <= front_slip + 0.002, "the centre plane slips no more than the front third")
	view.free()
	quit(t.finish())


func _slip(cam: Camera3D, plane: Vector3, samples: Array[Vector3], vp: Vector2i,
		look: Vector3) -> float:
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	cam.global_position = Vector3(0.0, look.y, 10.0)
	cam.look_at(look)
	field.call("note_camera", cam, plane)
	var before: Array[Vector2] = []
	for p in samples:
		before.append(cam.unproject_position(p) / Vector2(vp))
	cam.global_position = Vector3(1.8, look.y, 10.0)
	cam.look_at(look)
	field.call("note_camera", cam, plane)
	var err := 0.0
	for i in samples.size():
		var now: Vector2 = cam.unproject_position(samples[i]) / Vector2(vp)
		var hist: Vector2 = field.call("reproject_uv", now)
		err += hist.distance_to(before[i])
	field.free()
	return err / float(samples.size())
