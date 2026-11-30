extends SceneTree

# BEAUTY_2000 1725 — slider tracks fill in the primary colour, and the grab grows on touch.
# The track stays a thin visible line with a distinct handle; a thick fill in the
# panel's own colour reads as a progress bar with no handle.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_slider_chrome")
	var host := Control.new()
	root.add_child(host)
	var value := Label.new()
	var slider := PanelTheme.add_slider_row(host, "Light", 0.0, 1.0, 0.01, value)
	t.check(slider.has_theme_stylebox_override("grabber_area"), "the filled track is themed")
	var fill := slider.get_theme_stylebox("grabber_area") as StyleBoxFlat
	t.check(fill != null and fill.bg_color == PanelTheme.PRIMARY_BG, "the fill is the primary colour")
	var track := slider.get_theme_stylebox("slider") as StyleBoxFlat
	t.check(track != null and track.get_minimum_size().y <= 6.0, "the track is a thin line")
	t.check(track != null and track.bg_color.a >= 0.3
		and not track.bg_color.is_equal_approx(PanelTheme.BG), "the empty track is visible on the panel")
	var grab := slider.get_theme_icon("grabber")
	t.check(grab != null and grab.get_size() == Vector2(14, 14), "a mouse grab is 14 px")
	var img: Image = grab.get_image() if grab != null else null
	if img != null:
		var centre: Color = img.get_pixel(img.get_width() >> 1, img.get_height() >> 1)
		t.check(not centre.is_equal_approx(PanelTheme.PRIMARY_BG), "the handle stands apart from the fill")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(theme.contains("26 if touch else 14"), "a touch grab is larger than a mouse grab")
	t.check(theme.contains("style_slider(s)"), "every slider row picks up the chrome")
	host.queue_free()
	quit(t.finish())
