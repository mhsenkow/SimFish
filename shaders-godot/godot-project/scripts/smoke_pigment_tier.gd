extends SceneTree

# BEAUTY_2000 0215 — pigment resolution follows the quality tier.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_tier")
	var field: Node = load("res://scripts/pigment_field.gd").new()
	root.add_child(field)
	await process_frame
	var a := field.get_node("PigmentA") as SubViewport
	t.check(a.size == Vector2i(256, 144), "tier 0 is 256 by 144")
	field.call("apply_tier", 1)
	t.check(a.size == Vector2i(192, 108), "tier 1 is 192 by 108")
	field.call("apply_tier", 2)
	t.check(a.size == Vector2i(4, 4), "tier 2 turns the buffer off")
	t.check(int(field.call("tier")) == 2, "tier() reports the parked state")
	var src: String = FileAccess.get_file_as_string("res://scripts/pigment_field.gd")
	t.check(src.contains("if _tier >= 2:"), "tier 2 does not step the field")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("pigment_gain\", 0.0"), "parked pigment does not feed the look")
	field.free()
	quit(t.finish())
