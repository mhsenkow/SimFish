extends SceneTree

# BEAUTY_2000 1739 — phone controls stay in one thumb's reach and honour the touch floor.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_mobile_thumb")
	var hud: Control = load("res://scripts/mobile_hud.gd").new()
	root.add_child(hud)
	await process_frame
	var seg: Variant = hud.call("_segment_size")
	t.check(seg is Vector2, "segments have a size")
	if seg is Vector2:
		var got: Vector2 = seg
		t.check(got.x >= 44.0 and got.y >= 30.0, "a segment is at least a thumb target")
	var src: String = FileAccess.get_file_as_string("res://scripts/mobile_hud.gd")
	t.check(src.contains("touch_size(get_viewport(), 44.0)"), "segments grow with the touch floor")
	t.check(src.contains("_action_container.offset_top - 8.0"), "tools sit above the thumb cluster")
	hud.free()
	quit(t.finish())
