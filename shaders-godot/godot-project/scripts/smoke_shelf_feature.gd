extends SceneTree

# BEAUTY_2000 1738 — a minimal HUD stays hidden until the pointer finds an edge.
# BEAUTY_2000 1748 (reverted) — every shelf card is one size, so the grid stays even.
# BEAUTY_2000 1753 — older toasts shrink so three can share the stack.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_shelf_feature")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var stack: String = FileAccess.get_file_as_string("res://scripts/toast_stack.gd")
	t.check(cfg.contains("var minimal_hud: bool = false"), "minimal HUD is a setting")
	t.check(main.contains("func _minimal_hud_hidden"), "the HUD can stay off the glass")
	t.check(main.contains("36.0"), "it returns at the screen edge")
	t.check(not menu.contains("featured"), "the latest tank is not enlarged")
	t.check(stack.contains("Vector2(0.92, 0.92)"), "older toasts compress")
	t.check(stack.contains("MAX_VISIBLE: int = 3"), "at most three toasts stay up")
	quit(t.finish())
