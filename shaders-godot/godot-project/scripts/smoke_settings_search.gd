extends SceneTree

# BEAUTY_2000 0595 — the render panel can be searched by keyword.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_settings_search")
	var src: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(src.contains("SettingsSearch"), "the render panel has a search field")
	t.check(src.contains("_tag_search(_palette_check, \"palette\")"), "palette rows carry the word")
	t.check(src.contains("_tag_search(palette_body.get_child(palette_body.get_child_count() - 1), \"dither\")"), "dither rows carry the word")
	t.check(src.contains("_tag_search(_crt_mode_option, \"crt\")"), "CRT rows carry the word")
	t.check(src.contains("func _search_hit"), "a query hides rows that do not match")
	quit(t.finish())
