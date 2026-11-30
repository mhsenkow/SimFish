extends SceneTree

# BEAUTY_2000 1772 — system cursor shapes: arrow at rest, a grab hand for a
# drag, a pointing hand over a creature. (A drawn 16 px ring replaced the
# arrow over panels too and was reverted.)
# BEAUTY_2000 1779 — hunger, sleep, courting, and illness mark a hovered fish.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hover_marks")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(not main.contains("set_custom_mouse_cursor"), "the system arrow is never replaced")
	t.check(main.contains("Input.CURSOR_DRAG"), "a drag uses a grab hand")
	t.check(main.contains("Input.CURSOR_POINTING_HAND"), "a creature under the pointer can be clicked")
	t.check(main.contains("\"○\""), "hunger has a mark")
	t.check(main.contains("\"☾\""), "sleep has a mark")
	t.check(main.contains("\"♥\""), "courting has a mark")
	t.check(main.contains("\"+\""), "illness has a mark")
	quit(t.finish())
