extends SceneTree

# BEAUTY_2000 1841 — the score follows the picture.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_picture_music")
	var script: GDScript = load("res://scripts/ambient_audio.gd") as GDScript
	t.check(script != null, "ambient audio loads")
	if script == null:
		quit(t.finish())
		return
	var audio: Node = script.new()
	var water: Dictionary = audio.picture_mix("watercolor")
	var pixel: Dictionary = audio.picture_mix("pixel")
	var ink: Dictionary = audio.picture_mix("ink")
	var lantern: Dictionary = audio.picture_mix("lantern")
	t.check(float(water["pad"]) > float(pixel["pad"]), "watercolor leans on the pad")
	t.check(float(pixel["lead"]) > float(water["lead"]), "pixel leans on the lead")
	t.check(float(ink["arp"]) < float(pixel["arp"]), "ink stays sparse")
	t.check(float(lantern["pad"]) > 1.2 and float(lantern["hat"]) < 0.3, "lantern is a slow pad")
	audio._smooth["day_phase"] = 0.5
	t.check(audio._dusk_amount() > 0.8, "dusk is the golden hour")
	audio._smooth["day_phase"] = 0.04
	t.check(audio._night_amount() > 0.6, "night is the low hour")
	t.check(audio.harmony_voices(0.1, 0.0) < audio.harmony_voices(0.95, 0.2),
		"a thriving tank has a fuller chord")
	var heard: Dictionary = {}
	for family in ["tetra", "guppy", "gourami", "loach", "pleco", "shrimp", "snail"]:
		var off: int = audio._species_offset(family)
		t.check(off != 0, "%s has a pitch" % family)
		heard[off] = true
	t.check(heard.size() >= 5, "the families do not share one pitch")
	var src: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	var env_at: int = src.find("func _environment_enabled")
	var env_body: String = src.substr(env_at, 280)
	t.check(not env_body.contains("_master_enabled"), "tank sounds stay when the score is off")
	t.check(src.contains("play_feed_motif"), "feeding has a small figure")
	t.check(src.contains("cinema_on"), "cinema brings the music forward")
	t.check(src.contains("_photo_framing"), "photo mode ducks the score")
	var cfg := root.get_node_or_null("TankConfig")
	t.check(cfg != null and cfg.get("music_visual_beat") != null, "the visual beat is optional")
	if cfg != null:
		var prev: bool = bool(cfg.music_visual_beat)
		cfg.music_visual_beat = false
		t.equals(SimTopdown.caustic_beat_pulse(), 0.0, "the beat can be switched off")
		cfg.music_visual_beat = prev
	quit(t.finish())
