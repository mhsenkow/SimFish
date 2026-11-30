extends SceneTree

# BEAUTY_2000 1901 — dawn, day, dusk, blue hour and night are different lights.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_day_keyframes")
	t.check(WorldAtmosphere.golden_span() >= 0.12, "dusk lasts at least an eighth of the day")
	var dawn: Dictionary = WorldAtmosphere.day_keyframe(0.08)
	var day: Dictionary = WorldAtmosphere.day_keyframe(0.30)
	var dusk: Dictionary = WorldAtmosphere.day_keyframe(0.50)
	var blue: Dictionary = WorldAtmosphere.day_keyframe(0.64)
	var night: Dictionary = WorldAtmosphere.day_keyframe(0.90)
	t.equals(String(dawn["period"]), "dawn", "morning is dawn")
	t.equals(String(day["period"]), "day", "the middle is day")
	t.equals(String(dusk["period"]), "dusk", "the amber hour is dusk")
	t.equals(String(blue["period"]), "blue", "after dusk is blue hour")
	t.equals(String(night["period"]), "night", "the dark is night")
	t.check(float(day["energy"]) > float(dusk["energy"]), "day is brighter than dusk")
	t.check(float(night["energy"]) < float(dawn["energy"]), "night is dimmer than dawn")
	var dawn_c: Color = dawn["color"]
	var day_c: Color = day["color"]
	var blue_c: Color = blue["color"]
	t.check(dawn_c.r > day_c.r, "dawn is rosier than day")
	t.check(blue_c.b > day_c.b, "blue hour is cooler than day")
	var siesta: Dictionary = WorldAtmosphere.day_keyframe(0.33, true)
	var plain: Dictionary = WorldAtmosphere.day_keyframe(0.33, false)
	t.check(float(siesta["energy"]) < float(plain["energy"]), "a planted midday can rest")
	var ln: Dictionary = WorldAtmosphere.day_night_lighting(null, null)
	t.check(ln.has("key_color") and ln.has("period"), "the lighting bundle names the hour")
	var day_src: String = FileAccess.get_file_as_string("res://scripts/day_timeline.gd")
	t.check(day_src.contains("bands"), "the timeline paints the periods")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("day_follows_clock"), "the day can follow the clock")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("sim.day_phase"), "the sun walks east to west")
	quit(t.finish())
