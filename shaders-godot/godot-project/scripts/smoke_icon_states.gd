extends SceneTree

# BEAUTY_2000 1771 — pixel look uses block type; other looks keep the line marks.
# BEAUTY_2000 1776 — icon rest, hover, press, and disabled colours come from the theme.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_icon_states")
	var icons: String = FileAccess.get_file_as_string("res://scripts/ui_icons.gd")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	t.check(icons.contains("FONT_MONO"), "pixel icons use the block face")
	t.check(icons.contains("look_is_pixel()"), "the pixel look is the switch")
	t.check(theme.contains("func look_is_pixel"), "the look can say it is pixel")
	t.check(icons.contains("func apply_icon_states"), "icons share one set of states")
	t.check(icons.contains("fg_for(\"dim\")"), "a disabled icon uses the dim token")
	t.check(icons.contains("fg_for(\"title\")"), "a hover uses the title token")
	quit(t.finish())
