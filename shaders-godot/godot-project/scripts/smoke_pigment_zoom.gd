extends SceneTree

# BEAUTY_2000 0235 — a stamp stays the same number of voxels wide at any zoom.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_zoom")
	var src: String = FileAccess.get_file_as_string("res://scripts/pigment_field.gd")
	t.check(src.contains("const VOXEL_M := 0.32"), "the ruler is one voxel")
	t.check(src.contains("voxel_uv * (radius / VOXEL_M)"), "stamp width scales with that voxel")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	var view := SubViewport.new()
	view.size = Vector2i(256, 144)
	root.add_child(view)
	var cam := Camera3D.new()
	cam.current = true
	view.add_child(cam)
	await process_frame
	cam.global_position = Vector3(0.0, 0.0, 8.0)
	cam.look_at(Vector3.ZERO)
	var far_one := _radius(field, cam, VOXEL)
	var far_two := _radius(field, cam, VOXEL * 2.0)
	cam.global_position = Vector3(0.0, 0.0, 4.0)
	cam.look_at(Vector3.ZERO)
	var near_one := _radius(field, cam, VOXEL)
	t.check(far_one > 0.004 and near_one > far_one, "zooming in widens the wake")
	t.approx(near_one / far_one, 2.0, "half the distance doubles the wake", 0.35)
	t.approx(far_two / far_one, 2.0, "two voxels are twice one voxel", 0.15)
	field.free()
	view.free()
	quit(t.finish())


const VOXEL := 0.32


func _radius(field: Node, cam: Camera3D, world_r: float) -> float:
	field.call("clear_stamps")
	field.call("stamp", Vector3.ZERO, world_r, Color(0.4, 0.5, 0.6), 1.0, 0.0, cam)
	var queued: Array = field.get("_queue")
	if queued.is_empty():
		return -1.0
	return float(queued[0].get("radius", -1.0))
