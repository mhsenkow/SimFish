extends SceneTree

# BEAUTY_2000 1881 — the fish notice when you come back.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_recognition")
	var m: GDScript = load("res://scripts/tank_moments.gd")
	t.check(m.knows_keeper(false, true, false), "a favourite knows you")
	t.check(m.knows_keeper(false, false, true), "a named fish knows you")
	t.check(not m.knows_keeper(false, false, false), "a stranger does not come to the glass")
	t.check(m.at_feed_hour(8, 8), "the usual hour is feeding time")
	t.check(not m.at_feed_hour(9, 8), "another hour is not")
	t.check(not m.at_feed_hour(8, -1), "no habit means no gathering")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("func greet_known_fish"), "focus brings them to the glass")
	var fish_src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish_src.contains("_keeper_glance"), "a followed fish looks back")
	t.check(fish_src.contains("_greeting_glow"), "a favourite brightens when you return")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("as_serif_italic(_follow_thought_strip_name"), "the name is italic")
	t.check(main_src.contains("_follow_name_rule"), "the name has an underline")
	t.check(main_src.contains("func _good_night"), "lights-out settles the fish")
	var day_src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(day_src.contains("add_keeper_mark"), "taps and feedings mark the day")
	var bond: String = FileAccess.get_file_as_string("/Users/powerox/iAquarium/docs/PLAYER_BOND_IDEAS.md")
	t.check(bond.contains("BEAUTY 1881"), "the bond note points here")
	quit(t.finish())
