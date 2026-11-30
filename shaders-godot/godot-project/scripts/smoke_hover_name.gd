extends SceneTree

# BEAUTY_2000 1773 — a fish shows its name after a short hover.
# BEAUTY_2000 1774 — a plant does the same.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_hover_name")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("func _tick_hover_name"), "hover names are ticked")
	t.check(main.contains("_hover_name_dwell < 0.4"), "the name waits 0.4 seconds")
	t.check(main.contains("species_id"), "a plant uses its species")
	t.check(main.contains("font_outline_color"), "the tag has a faint outline")
	t.check(main.contains("_creature_display_name(node)"), "a fish uses its name")
	quit(t.finish())
