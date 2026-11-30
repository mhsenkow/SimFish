extends SceneTree

# BEAUTY_2000 1945 — a later photo can sit beside the first week.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_album_metrics")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("func _note_album_pair"), "the album can pair two photos")
	t.check(main_src.contains("_then_now.png"), "the pair is its own picture")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	t.check(audio.contains("_cached_room_kind = _room_kind"), "room tone is copied before the music thread")
	t.check(audio.contains("_cached_rain"), "rain is copied before the music thread")
	var img := Image.create(12, 9, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.4, 0.8))
	var report: Dictionary = FrameMetrics.read(img)
	t.check(report.has("edge_density"), "a frame reports edge density")
	t.check(report.has("sat_top") and report.has("sat_mid") and report.has("sat_bed"),
		"a frame reports saturation in three bands")
	var looks: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(looks.contains("Fine type is harder to read."), "a hard look says so")
	quit(t.finish())
