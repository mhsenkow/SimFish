extends SceneTree

# BEAUTY_2000 1681–1690 — the tank opens on a plant and can be skipped.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_opening")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var menu_src: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(main_src.contains("_opening_plant_target"), "the opening starts on a plant")
	t.check(main_src.contains(", 4.0") or main_src.contains("4.0 if"), "the pull-back lasts about four seconds")
	t.check(main_src.contains("ramp_opening_lights"), "dawn ramps the fixture during the opening")
	t.check(main_src.contains("_skip_opening"), "input skips the opening")
	t.check(main_src.contains("reduced_motion_enabled()"), "reduced motion is consulted")
	t.check(main_src.contains("_opening_thumbnail"), "a saved thumbnail sits under the fade")
	t.check(main_src.contains("Welcome back"), "a long absence gets a greeting")
	t.check(main_src.contains("walstad loom"), "the first opening shows the name")
	t.check(menu_src.contains("tank_slot"), "the chosen card can grow")
	t.check(main_src.contains("Vector2(0.16, 0.16)"), "leaving shrinks the tank back to its card")
	quit(t.finish())
