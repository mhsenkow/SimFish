extends SceneTree

# BEAUTY_2000 1751 — a toast is frosted, rounded, one title line, icon on the left.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_toast_style")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("0.78"), "the toast fill is translucent")
	t.check(theme.contains("set_corner_radius_all(CORNER_PANEL)"), "the toast is rounded")
	var made: Toast = Toast.create({"title": "Fed", "icon": "●", "body": "The school came up."})
	var row := made.get_child(0) as HBoxContainer
	t.check(row != null, "the toast has a row")
	if row == null:
		made.free()
		quit(t.finish())
		return
	var mark := row.get_node_or_null("ToastIcon") as Label
	t.check(mark != null and mark.text == "●" and mark.get_index() == 0, "the icon sits on the left")
	var title_line := ""
	var vb := row.get_child(1)
	for child in vb.get_children():
		if child is Label and String((child as Label).text) == "Fed":
			title_line = "Fed"
			t.check((child as Label).autowrap_mode == TextServer.AUTOWRAP_OFF, "the title stays one line")
	t.check(title_line == "Fed", "the title is not glued to the icon")
	made.free()
	quit(t.finish())
