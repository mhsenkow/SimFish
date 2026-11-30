extends SceneTree

# BEAUTY_2000 1871 — the tank marks a few days, and only once.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_tank_moments")
	var m: GDScript = load("res://scripts/tank_moments.gd")
	t.check(m.first_dawn(0.4, 0.05, ""), "a young tank's first dawn is marked")
	t.check(not m.first_dawn(0.4, 0.05, "first_dawn"), "the first dawn happens once")
	t.check(not m.first_dawn(4.0, 0.05, ""), "an old tank does not replay it")
	t.equals(m.due_milestone(8, ""), 7, "day 8 still owes the week")
	t.equals(m.due_milestone(40, "day_7"), 30, "the next mark is the month")
	t.equals(m.due_milestone(10, "day_7"), 0, "a marked week stays marked")
	t.check(m.album_line(100).contains("album"), "a milestone asks for the album")
	t.check(m.farewell_line("Minnow").contains("Minnow"), "a farewell names the fish")
	t.check(m.visitor_due(0.8, 0.001), "a night can bring a visitor")
	t.check(not m.visitor_due(0.2, 0.001), "daylight does not")
	t.check(m.perfect_moment(0.7, 6, ""), "golden hour with a school is a hint")
	t.check(not m.perfect_moment(0.7, 6, "photo_hint"), "the hint is once")
	var pair: String = m.return_pair("4 fish, day 2", "6 fish, day 9")
	t.check(pair.contains("Before") and pair.contains("Now"), "a return has a before and an after")
	t.check(m.camera_for_moments(false) == false, "the moment camera can stay still")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(src.contains("_fade_farewell_color"), "a death fades the colour")
	var sim_src: String = FileAccess.get_file_as_string("res://scripts/sim_driver.gd")
	t.check(sim_src.contains("farewell_line"), "a death is written down")
	t.check(not sim_src.contains("_push_notification(\"death\""), "a death does not pop a toast")
	quit(t.finish())
