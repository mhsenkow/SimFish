extends SceneTree

# BEAUTY_2000 1794 — a button is at least a finger wide on a touch device.
# BEAUTY_2000 1796 — a button has a name a screen reader can say.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_touch_names")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("func _seal_button"), "buttons are sealed for touch")
	t.check(theme.contains("touch_size("), "the seal uses the touch floor")
	t.check(theme.contains("MIN_TOUCH_INCHES"), "the floor is the finger minimum")
	var btn := PanelTheme.make_secondary_button("Feed")
	t.check(btn.accessibility_name == "Feed", "the button says its name")
	t.check(btn.tooltip_text == "Feed", "the name is also the tooltip")
	var icon := PanelTheme.make_icon_button("×")
	icon.tooltip_text = "Close"
	PanelTheme._name_button(icon)
	t.check(icon.accessibility_name == "Close", "a glyph button uses its tooltip")
	btn.free()
	icon.free()
	quit(t.finish())
