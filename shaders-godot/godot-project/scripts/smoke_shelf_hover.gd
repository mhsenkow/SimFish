extends SceneTree

# BEAUTY_2000 1743 — a shelf card lifts, brightens, and the water speeds up.
# BEAUTY_2000 1746 — cards arrive 40 ms apart.
# BEAUTY_2000 1757 — a toast click can look at its subject.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_shelf_hover")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var shader: String = FileAccess.get_file_as_string("res://shaders/tank_preview.gdshader")
	var toast: String = FileAccess.get_file_as_string("res://scripts/toast.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(menu.contains("rest_y - 2.0"), "a card lifts 2 px")
	t.check(menu.contains("1.08, 1.08, 1.06"), "a card brightens")
	t.check(menu.contains("shimmer_speed"), "the water can speed up")
	t.check(shader.contains("uniform float shimmer_speed = 1.0"), "shimmer stays calm until hover")
	t.check(menu.contains("float(step) * 0.04"), "cards stagger by 40 ms")
	t.check(toast.contains("_focus.call()"), "a toast click can focus")
	t.check(main.contains("func _focus_toast_subject"), "the camera can find that subject")
	var called: Array = []
	var made: Toast = Toast.create({
		"title": "A birth",
		"body": "A fry hatched.",
		"focus": func() -> void: called.append(true),
	})
	made._gui_input(_click())
	t.check(called.size() == 1, "the click ran the focus")
	quit(t.finish())


func _click() -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	return ev
