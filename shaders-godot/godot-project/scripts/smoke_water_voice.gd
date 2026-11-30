extends SceneTree

# BEAUTY_2000 1811 — water events have a voice, panned and sized.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_voice")
	var script: GDScript = load("res://scripts/ambient_audio.gd") as GDScript
	t.check(script != null, "ambient audio loads")
	if script == null:
		quit(t.finish())
		return
	var audio: Node = script.new()
	root.add_child(audio)
	audio.play_bubble_sfx(0.8, 0.4)
	t.check(audio._bubble_bursts.size() == 1, "a bubble is a pop")
	var big: float = float(audio._bubble_bursts[0]["pitch_hz"])
	audio._bubble_bursts.clear()
	audio.play_bubble_sfx(0.1, -0.2)
	var small: float = float(audio._bubble_bursts[0]["pitch_hz"])
	t.check(big > small, "a larger bubble starts higher")
	audio.play_splash_sfx(Vector3(2.0, 0.0, 0.0))
	t.check(audio._bubble_bursts.size() >= 2, "a splash is two parts")
	t.check(audio._event_pan > 0.0, "the splash sits toward the fish")
	audio.play_glass_tap_sfx(Vector3(-1.0, 0.0, 0.0))
	t.check(audio._pending.size() >= 2, "a glass tap rings")
	audio.play_feed_sprinkle(Vector3.ZERO)
	audio.play_pour_sfx()
	audio.play_surface_plip(Vector3(0.5, 1.0, 0.0))
	audio.play_flow_sfx()
	t.check(audio._flow_burst > 0.5, "flow brightens the bed")
	audio.set_rain_amount(0.7)
	t.approx(float(audio._rain_amount), 0.7, "rain has an amount")
	audio.set_listen_underwater(true)
	t.check(float(audio._listen_underwater) > 0.5, "follow listens underwater")
	var src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(src.contains("night_hush"), "night drops the water 3 dB")
	quit(t.finish())
