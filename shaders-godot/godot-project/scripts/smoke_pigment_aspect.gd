extends SceneTree

# BEAUTY_2000 0236 — both pigment buffers rebuild when the aspect changes.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_aspect")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var layout := main_src.substr(main_src.find("func _apply_display_layout"), 280)
	t.check(layout.contains("_sync_pigment_aspect()"), "display layout refreshes the pigment aspect")
	var sync := main_src.substr(main_src.find("func _sync_pigment_aspect"), 420)
	t.check(sync.contains("apply_aspect"), "the refresh rebuilds through the field")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	var a := field.get_node("PigmentA") as SubViewport
	var b := field.get_node("PigmentB") as SubViewport
	t.check(a.size == Vector2i(256, 144) and b.size == Vector2i(256, 144), "16:9 starts at 256 by 144")
	t.check(not bool(field.call("apply_aspect", 16.0 / 9.0)), "the same aspect does not rebuild")
	t.check(bool(field.call("apply_aspect", 21.0 / 9.0)), "a wider frame rebuilds both buffers")
	t.check(a.size == b.size, "both buffers share the new size")
	t.check(a.size.x > a.size.y, "the wide frame is wider than it is tall")
	t.approx(float(a.size.x) / float(a.size.y), 21.0 / 9.0, "the buffer matches the new aspect", 0.05)
	t.check(bool(field.call("apply_aspect", 9.0 / 16.0)), "a tall frame rebuilds again")
	t.check(a.size.y > a.size.x and a.size == b.size, "both buffers become portrait")
	field.free()
	quit(t.finish())
