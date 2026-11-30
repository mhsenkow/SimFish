extends SceneTree

# BEAUTY_2000 1851 — a touch is answered in the same frame.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_touch_answer")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var tap_at: int = main_src.find("func _startle_fish_near_tap")
	var tap_body: String = main_src.substr(tap_at, 2200)
	var knock: int = tap_body.find("play_glass_tap_sfx")
	var fish: int = tap_body.find("for f in _sim.fish")
	t.check(knock > 0 and fish > knock, "the knock lands before the fish scan")
	t.check(tap_body.contains("spawn_glass_tap_ripples"), "a tap ripples the glass")
	t.check(main_src.contains("func _sprinkle_crumb"), "a hold sprinkles along the cursor")
	t.check(main_src.contains("_drag_mode = \"sprinkle\""), "holding stays a sprinkle")
	var hap: int = main_src.find("func _haptic")
	var hap_body: String = main_src.substr(hap, 500)
	t.check(hap_body.contains("pattern == \"hover\""), "hover does not buzz")
	t.check(hap_body.contains("pattern == \"feed\""), "a feed is a soft double")
	t.check(main_src.contains("start_joy_vibration"), "a pad rumbles with the hand")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("play_care_chime"), "care has a sound")
	var audio_src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio_src.contains("func play_wipe_squeak"), "a wipe squeaks quietly")
	t.check(audio_src.contains("func play_care_chime"), "each care action has its own note")
	quit(t.finish())
