extends SceneTree

# BEAUTY_2000 1763 — a resident row shows age and a mood dot, with favourites first.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_resident_rows")
	var src: String = FileAccess.get_file_as_string("res://scripts/residents_panel.gd")
	t.check(src.contains("name = \"MoodDot\""), "each resident has a mood dot")
	t.check(src.contains("_age_label(c)"), "age stays on the row")
	t.check(src.contains("favorites first"), "favourites sort first")
	var panel := ResidentsPanel.new()
	var minute := _aged(90.0)
	var few := _aged(5.0)
	t.equals(panel._age_label(minute), "1m", "a minute of age reads in minutes")
	t.equals(panel._age_label(few), "5s", "a few seconds stay in seconds")
	minute.free()
	few.free()
	panel.free()
	quit(t.finish())


func _aged(seconds: float) -> Node:
	var n := Node.new()
	n.set_meta("age", seconds)
	return n
