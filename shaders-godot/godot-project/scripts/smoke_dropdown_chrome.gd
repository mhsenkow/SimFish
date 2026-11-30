extends SceneTree

# BEAUTY_2000 1726 — dropdown menus use the same chrome as the panels.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_dropdown_chrome")
	var host := Control.new()
	root.add_child(host)
	var box := PanelTheme.add_dropdown_row(host, "Shape")
	box.add_item("Bowl")
	var popup := box.get_popup()
	t.check(popup.has_theme_stylebox_override("panel"), "the menu has panel chrome")
	var panel := popup.get_theme_stylebox("panel") as StyleBoxFlat
	t.check(panel != null and panel.border_color == PanelTheme.BORDER, "the menu border matches the panels")
	t.check(popup.has_theme_stylebox_override("hover"), "a row highlights inside the menu")
	t.check(box.has_theme_stylebox_override("normal"), "the closed control matches too")
	host.queue_free()
	quit(t.finish())
