extends SceneTree

# BEAUTY_2000 1966 — a meaningful sound also shows a word.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_sound_cue")
	var audio: String = FileAccess.get_file_as_string("res://scripts/ambient_audio.gd")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(audio.contains("func _show_cue_twin"), "a sound can ask for a picture")
	t.check(audio.contains("\"birth\": \"A birth\""), "a birth is named")
	t.check(audio.contains("\"death\": \"A farewell\""), "a death is named")
	t.check(audio.contains("\"eat\": \"Feeding\""), "feeding is named")
	t.check(main.contains("func show_sound_cue"), "the tank shows that word")
	quit(t.finish())
