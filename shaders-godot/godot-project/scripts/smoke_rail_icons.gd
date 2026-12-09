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
	t.check(UiIcons.rail_uses_drawn_icon("settings"), "settings maps to a baked nav asset")
	t.check(a.get_theme_font_size("font_size") == b.get_theme_font_size("font_size"), "rail icons share one size")
	t.check(a.icon != null and b.icon == null, "settings uses drawn nav; light falls back without a baked asset")
	t.check(a.text == "" and b.text != "", "drawn rail marks clear button text")
	a.free()
	b.free()
	quit(t.finish())
