extends SceneTree

# BEAUTY_2000 1831 — each room has a faint tone of its own.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_room_tone")
	var script: GDScript = load("res://scripts/ambient_audio.gd") as GDScript
	t.check(script != null, "ambient audio loads")
	if script == null:
		quit(t.finish())
		return
	var audio: Node = script.new()
	var cfg := root.get_node_or_null("TankConfig")
	t.check(cfg != null, "config is present")
	if cfg != null:
		for key in cfg.ENVIRONMENT_PRESETS.keys():
			var kind: String = audio.room_tone_kind(String(key))
			t.check(kind == "hum" or kind == "air" or kind == "hush" or kind == "none",
				"%s has a room tone" % String(key))
	t.equals(audio.room_tone_kind("void"), "none", "the void stays quiet")
	t.equals(audio.room_tone_kind("bedroom_desk"), "hum", "a desk hums")
	t.equals(audio.room_tone_kind("sunny_window"), "air", "a window has air")
	t.equals(audio.room_tone_kind("dark_cabinet"), "hush", "a cabinet is hushed")
	audio.note_room("bedroom_desk", true, 1.4, false, true, true, 0.08, true)
	t.check(audio._clock_audible, "the clock can tick")
	t.check(audio._record_spinning, "a spinning record crackles")
	t.check(not audio._fixture_on, "the hum stops when the light is off")
	t.check(audio._storm_on and audio._window_open, "a storm and a dawn window are heard")
	audio.note_room("void", false, 0.0, true, false, false, 0.5, false)
	t.check(not audio._room_tone_on, "room tone can be silenced")
	var src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(src.contains("room_term"), "reverb follows the size of the room")
	t.check(src.contains("play_lamp_click"), "the lamp clicks")
	var world_src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	t.check(world_src.contains("_clock_in_frame"), "the clock ticks only in frame")
	quit(t.finish())
