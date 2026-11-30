extends SceneTree

# BEAUTY_2000 1737 — rail icons share one stroke and one size.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_rail_icons")
	var a := Button.new()
	var b := Button.new()
	root.add_child(a)
	root.add_child(b)
	UiIcons.apply_rail_button(a, "settings", false)
	UiIcons.apply_rail_button(b, "light", false)
	PanelTheme.style_rail_button(a, false)
	PanelTheme.style_rail_button(b, true)
	t.check(a.get_theme_font("font") == b.get_theme_font("font"), "rail icons share one stroke")
	t.check(a.get_theme_font_size("font_size") == b.get_theme_font_size("font_size"), "rail icons share one size")
	t.check(a.text != "" and b.text != "" and a.icon == null and b.icon == null, "the marks are glyphs, not pictures")
	a.free()
	b.free()
	quit(t.finish())
