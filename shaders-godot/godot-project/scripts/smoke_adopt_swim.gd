extends SceneTree

# BEAUTY_2000 1766 (reverted) — each adopt candidate shows its body, accent and
# tail colours. A shimmering water tile with a tiny swimmer hid the palette the
# player is choosing between.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_adopt_swim")
	var src: String = FileAccess.get_file_as_string("res://scripts/adopt_panel.gd")
	t.check(not src.contains("tank_preview.gdshader"), "the colours are not hidden behind a water tile")
	t.check(src.contains("for i in 3:"), "there are three candidates")
	t.check(src.contains("\"base_color\"") and src.contains("\"accent_color\"") and src.contains("\"tail_color\""),
		"body, accent and tail each get a swatch")
	quit(t.finish())
