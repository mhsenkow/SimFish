extends SceneTree

# Shelf cards: click-to-rename, icon actions, no permanent "Rename" word.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_shelf_rename")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	var icons: String = FileAccess.get_file_as_string("res://scripts/ui_icons.gd")
	t.check(icons.contains("func menu_glyph"), "menu glyphs stay compact for icon buttons")
	t.check(menu.contains("menu_glyph(\"edit\")"), "rename uses a pencil glyph")
	t.check(menu.contains("menu_glyph(\"duplicate\")"), "duplicate is an icon button")
	t.check(menu.contains("menu_glyph(\"delete\")"), "delete is an icon button")
	t.check(menu.contains("CURSOR_IBEAM"), "the title invites typing")
	t.check(menu.contains("Click to rename"), "the title explains the gesture")
	t.check(menu.contains("KEY_ESCAPE"), "Escape cancels an inline rename")
	t.check(menu.contains("func _sync_rename_hint"), "hover reveals the pencil")
	t.check(menu.contains("MOUSE_FILTER_IGNORE"), "an idle pencil does not steal clicks")
	t.check(menu.contains("hint.visible = hovered"), "desktop hides the pencil off-hover")
	t.check(not menu.contains("make_ghost_button(UiIcons.menu_label(\"edit\"))"),
		"rename is no longer a permanent text link")
	t.check(not menu.contains("make_ghost_button(UiIcons.menu_label(\"duplicate\"))"),
		"duplicate is no longer a text ghost")
	quit(t.finish())
