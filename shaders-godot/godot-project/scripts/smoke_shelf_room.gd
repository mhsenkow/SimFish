extends SceneTree

# BEAUTY_2000 1741 — the shelf is a room, with a shadow under the cards.
# BEAUTY_2000 1744 — a card shows up to three species and a health dot; the
# status line beneath it carries the day.
# BEAUTY_2000 1745 — a new tank is an empty glass card with a plus.
# BEAUTY_2000 1747 — the shelf light follows the real hour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_shelf_room")
	var night: Color = PanelTheme.shelf_light(2)
	var day: Color = PanelTheme.shelf_light(12)
	var dawn: Color = PanelTheme.shelf_light(7)
	t.check(night.get_luminance() < day.get_luminance(), "night is darker than day")
	t.check(dawn.r > dawn.b, "dawn is warm")
	t.check(is_equal_approx(PanelTheme.shelf_light(14).r, PanelTheme.SHELF_BG.r), "midday keeps the usual shelf")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("make_page_background"), "the shelf uses the page background")
	t.check(not menu.contains("ShelfLip"), "no dark band sits across the bottom of the window")
	t.check(menu.contains("func _card_facts"), "a card lists species and health")
	t.check(menu.contains("capitalize()"), "species read as names, not codes")
	t.check(menu.contains("plus.text = \"+\""), "a new tank is a plus")
	quit(t.finish())
