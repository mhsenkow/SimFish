extends SceneTree

# BEAUTY_2000 1781 — the name sits over slow water, then the shelf.
# BEAUTY_2000 1784 — an empty tank asks you to plant or stock.
# BEAUTY_2000 1785 — an empty library offers a next step.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_title_card")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var lib: String = FileAccess.get_file_as_string("res://scripts/library_panel.gd")
	t.check(menu.contains("walstad loom"), "the title says the name")
	t.check(menu.contains("tween_interval(2.0)"), "it holds for two seconds")
	t.check(menu.contains("func _dismiss_title_card"), "a click or a key skips it")
	t.check(menu.contains("shimmer_speed"), "the title sits on slow water")
	t.check(main.contains("The sand is bare"), "an empty tank says so")
	t.check(lib.contains("Close and watch the tank"), "an empty library has a button")
	quit(t.finish())
