extends SceneTree

# BEAUTY_2000 0264 — the airstone lifts a pale streak once a second.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_bubbles")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var emit := src.substr(src.find("func _emit_rising_bubbles"), 2800)
	t.check(emit.contains("_arm_bubble_column(base_pos)"), "the bubble column arms the pigment streak")
	var stamp := src.substr(src.find("func _stamp_bubble_column"), 240)
	t.check(stamp.contains("stamp_pigment(_bubble_column_pos, 0.18, Color(0.86, 0.93, 0.98), -0.12, 1.0)"),
		"negative density rises from the airstone")
	var tick := src.substr(src.find("func _tick_bubble_column"), 280)
	t.check(tick.contains("_bubble_column_t = 1.0"), "the streak stamps once a second")
	quit(t.finish())
