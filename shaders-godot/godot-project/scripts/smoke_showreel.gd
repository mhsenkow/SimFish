extends SceneTree

# Showreel playlist + shelf contract (store-video tour).


const ShowreelTour = preload("res://scripts/showreel_tour.gd")
const Picker := preload("res://scripts/scenario_picker.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_showreel")

	t.check(ShowreelTour.REEL.size() >= 8, "showreel has a store-length playlist")
	t.check(ShowreelTour.scene_count() == ShowreelTour.REEL.size(), "scene_count matches REEL")

	var seen: Dictionary = {}
	for entry in ShowreelTour.REEL:
		t.check(entry is Dictionary, "reel entry is a dictionary")
		var sid: String = String(entry.get("id", ""))
		t.check(not sid.is_empty(), "reel entry has id")
		t.check(not seen.has(sid), "reel id unique: %s" % sid)
		seen[sid] = true
		var sc: Dictionary = ShowreelTour.scenario_by_id(sid)
		t.check(not sc.is_empty(), "reel id '%s' exists in ScenarioPicker" % sid)
		t.in_range(float(entry.get("dwell_s", 0.0)), 8.0, 40.0,
			"%s dwell is recording-friendly" % sid)
		t.check(String(sc.get("name", "")) != "", "%s has a display name" % sid)

	# Shelf filter hides the dedicated slot.
	var fake_shelf: Array = [
		{"slot": 1, "name": "Quiet Garden"},
		{"slot": 2, "name": "Showreel", "showreel": true},
		{"slot": 3, "name": "Showreel · Iwagumi", ShowreelTour.META_FLAG: true},
	]
	var filtered: Array = ShowreelTour.filter_shelf_tanks(fake_shelf)
	t.equals(filtered.size(), 1, "showreel slots are hidden from the shelf")
	t.equals(int(filtered[0].get("slot", -1)), 1, "real tanks remain")

	# Persistence round-trip without touching real tank slots: write state only.
	ShowreelTour.stop()
	t.check(not ShowreelTour.is_active(), "stop clears active")
	var st_path: String = ShowreelTour.STATE_PATH
	var cfg := ConfigFile.new()
	cfg.set_value("showreel", "active", true)
	cfg.set_value("showreel", "paused", false)
	cfg.set_value("showreel", "index", 2)
	cfg.set_value("showreel", "slot", 99)
	cfg.save(st_path)
	t.check(ShowreelTour.is_active(), "active flag loads")
	t.equals(ShowreelTour.index(), 2, "index loads")
	t.equals(ShowreelTour.current_scenario_id(),
		String(ShowreelTour.REEL[2].get("id", "")), "current id follows index")
	ShowreelTour.set_paused(true)
	t.check(ShowreelTour.is_paused(), "pause persists")
	ShowreelTour.stop()
	t.check(not ShowreelTour.is_active(), "stop clears after load")

	# Menu + main source wiring (discoverability).
	var menu_src: String = FileAccess.get_file_as_string("res://scripts/tank_menu.gd")
	t.check(menu_src.contains("_start_showreel"), "tank menu starts the showreel")
	t.check(menu_src.contains("Showreel"), "Showreel label is discoverable on the shelf")
	t.check(menu_src.contains("WALSTAD_SHOWREEL") or menu_src.contains("wants_autostart"),
		"store capture can autostart the reel")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("_begin_showreel_presentation"), "main presents the reel")
	t.check(main_src.contains("_advance_showreel"), "main advances scenes")
	t.check(main_src.contains('\"Showreel\": func()'), "pad menu offers Showreel")
	var ctrl_src: String = FileAccess.get_file_as_string("res://scripts/controller_menu.gd")
	t.check(ctrl_src.contains("\"Showreel\""), "ControllerMenu lists Showreel")

	# Env / flag helpers.
	t.check(ShowreelTour.ENV_FLAG == "WALSTAD_SHOWREEL", "store env name is stable")
	t.check(ShowreelTour.FLAG_FILE.begins_with("user://"), "flag file is under user://")

	# Every reel template still has a hero cam (store framing).
	for entry in ShowreelTour.REEL:
		var sid2: String = String(entry.get("id", ""))
		var hero: Dictionary = Picker.hero_cam_for(sid2)
		t.check(hero.has("radius"), "%s has hero_cam radius" % sid2)

	quit(t.finish())
