extends SceneTree

# BEAUTY_2000 1704 — HUD, panel, and modal each have a shadow.
# BEAUTY_2000 1706 — painterly looks use paper panels and ink type.
# BEAUTY_2000 1715 — section headers track out a little.
# BEAUTY_2000 1740 — the photo HUD fades.
# BEAUTY_2000 1780 — the cursor hides in a quiet cinema.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_ui_look")
	var theme: String = FileAccess.get_file_as_string("res://scripts/panel_theme.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(theme.contains("func apply_elevation"), "shadows have one helper")
	t.check(theme.contains("ELEVATION_HUD") and theme.contains("ELEVATION_MODAL"), "three shadow levels")
	t.check(theme.contains("func apply_look"), "looks can restyle panels")
	t.check(theme.contains("PAPER_BG") and theme.contains("PAPER_INK"), "paper and ink tokens")
	t.check(theme.contains("spacing_glyph = 2"), "section headers track")
	t.check(main.contains("PanelTheme.apply_look"), "the live look restyles the UI")
	t.check(main.contains("func _fade_photo_control"), "the photo HUD fades")
	t.check(main.contains("CINEMA_CURSOR_IDLE_S: float = 3.0"), "cinema waits three seconds")
	t.check(main.contains("MOUSE_MODE_HIDDEN"), "a quiet cinema hides the cursor")
	quit(t.finish())
