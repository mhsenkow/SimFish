extends SceneTree

# BEAUTY_2000 #0220. Headless: the field builds, steps, caps stamps, and frees.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_field")
	var script: GDScript = load("res://scripts/pigment_field.gd")
	var field: Node = script.new()
	root.add_child(field)
	await process_frame
	t.check(field.get_node_or_null("PigmentA") != null, "PigmentA viewport exists")
	t.check(field.get_node_or_null("PigmentB") != null, "PigmentB viewport exists")
	t.check(field.call("texture") != null, "texture is non-null after one frame")
	var vp := SubViewport.new()
	vp.size = Vector2i(128, 128)
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.current = true
	vp.add_child(cam)
	cam.global_position = Vector3(0.0, 0.0, 4.0)
	await process_frame
	for i in 200:
		field.call("stamp", Vector3(0.0, 0.0, 0.0), 0.3, Color(0.2, 0.4, 0.8),
			0.2 + float(i) * 0.001, 0.0, cam)
	t.equals(int(field.call("stamp_count")), 32, "stamp queue keeps the 32 strongest")
	field.call("step", null, 0.05)
	var before: int = field.get_child_count()
	field.queue_free()
	await process_frame
	t.check(before >= 2, "field owned its viewports before free")
	t.check(not is_instance_valid(field), "field frees")
	quit(t.finish())
