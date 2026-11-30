extends SceneTree

# BEAUTY_2000 1772 — the cursor is a ring, a pinch, a hand, or an eye.
# BEAUTY_2000 1779 — hunger, sleep, courting, and illness mark a hovered fish.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hover_marks")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("return \"ring\""), "the resting cursor is a ring")
	t.check(main.contains("return \"pinch\""), "feeding uses a pinch")
	t.check(main.contains("return \"hand\""), "a drag uses a hand")
	t.check(main.contains("return \"eye\""), "inspect uses an eye")
	t.check(main.contains("\"○\""), "hunger has a mark")
	t.check(main.contains("\"☾\""), "sleep has a mark")
	t.check(main.contains("\"♥\""), "courting has a mark")
	t.check(main.contains("\"+\""), "illness has a mark")
	quit(t.finish())
