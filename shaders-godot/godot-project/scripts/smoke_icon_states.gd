extends SceneTree

# BEAUTY_2000 1771 — rail buttons are drawn icons in every look; HUD marks that
# have no drawing fall back to one colour-emoji set.
# BEAUTY_2000 1776 — glyph-only buttons take rest, hover, press, and disabled colours from the theme.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_icon_states")
	var icons: String = FileAccess.get_file_as_string("res://scripts/ui_icons.gd")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(icons.contains("Apple Color Emoji"), "marks use the colour emoji face")
	t.check(not icons.contains("FONT_MONO"), "the pixel look keeps the same marks")
	t.check(theme.contains("func look_is_pixel"), "the look can say it is pixel")
	t.check(icons.contains("func apply_icon_states"), "icons share one set of states")
	t.check(icons.contains("fg_for(\"dim\")"), "a disabled icon uses the dim token")
	t.check(icons.contains("fg_for(\"title\")"), "a hover uses the title token")
	var btn := Button.new()
	root.add_child(btn)
	UiIcons.apply_rail_button(btn, "settings", false)
	t.check(btn.icon != null and btn.text == "", "a rail button shows its drawn icon alone")
	UiIcons.apply_mark(btn, "settings")
	t.check(btn.text != "" and btn.text == UiIcons.mark_text("settings"), "a mark button shows its mark")
	t.check(btn.get_theme_font("font") == UiIcons.mark_font(), "a mark button uses the mark face")
	btn.free()
	quit(t.finish())
