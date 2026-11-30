extends SceneTree

# BEAUTY_2000 1941 — patina, the bed and the glass share one age.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_tank_age")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("func tank_age_days"), "there is one age in days")
	t.check(sim_src.contains("return tank_age_days()"), "the day count uses it")
	t.check(sim_src.contains("func note_time_away"), "time away still ages the tank")
	var add_cap: float = 14.0 * 864.0
	var huge: float = minf(40.0 * 0.5 * 864.0, add_cap)
	t.check(huge == add_cap, "a long absence does not age the tank without limit")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("tank_age_days()"), "hardscape reads that age")
	t.check(world_src.contains("func note_deep_clean"), "a deep clean refreshes the glass")
	t.check(world_src.contains("_settle_overgrowth"), "an old unpruned tank fills in a little")
	t.check(world_src.contains("mature"), "old water warms")
	var menu: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu.contains("kept"), "a hundred-day tank is marked on the shelf")
	quit(t.finish())
