extends SceneTree

# BEAUTY_2000 1735 — the day clock is a thin arc with a sun, a moon, and event marks.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_day_arc")
	var clock: Control = load("res://scripts/day_timeline.gd").new()
	root.add_child(clock)
	var mid: Vector2 = clock.call("_point_on_arc", 10.0, 160.0, 26.0, 0.5)
	var end: Vector2 = clock.call("_point_on_arc", 10.0, 160.0, 26.0, 0.0)
	t.check(mid.y < end.y, "the track rises into an arc")
	var src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(src.contains("_draw_mark(\"day\""), "the sun sits on the day")
	t.check(src.contains("_draw_mark(\"night\""), "the moon sits on the night")
	t.check(src.contains("keeper_marks"), "events mark the arc")
	clock.free()
	quit(t.finish())
