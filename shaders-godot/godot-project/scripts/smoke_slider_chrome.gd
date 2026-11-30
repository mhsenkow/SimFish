extends SceneTree

# BEAUTY_2000 1725 — slider tracks fill in the primary colour, and the grab grows on touch.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_slider_chrome")
	var host := Control.new()
	root.add_child(host)
	var value := Label.new()
	var slider := PanelTheme.add_slider_row(host, "Light", 0.0, 1.0, 0.01, value)
	t.check(slider.has_theme_stylebox_override("grabber_area"), "the filled track is themed")
	var fill := slider.get_theme_stylebox("grabber_area") as StyleBoxFlat
	t.check(fill != null and fill.bg_color == PanelTheme.PRIMARY_BG, "the fill is the primary colour")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("28 if touch else 16"), "a touch grab is larger than a mouse grab")
	t.check(theme.contains("style_slider(s)"), "every slider row picks up the chrome")
	host.queue_free()
	quit(t.finish())
