extends SceneTree

# BEAUTY_2000 0764 — a night fish can flash its eye.
# BEAUTY_2000 0768 — snow catches the moon now and then.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_eye_snow")
	var timing: String = FileAccess.get_file_as_string("res://scripts/fish_timing.gd")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var snow: String = FileAccess.get_file_as_string("res://shaders/mote.gdshader")
	t.check(timing.contains("func nocturnal_eyes"), "catfish and loaches are marked for eye shine")
	t.check(FishTiming.nocturnal_eyes("corydoras", "shuffle"), "a cory shines")
	t.check(FishTiming.nocturnal_eyes("mudsifter", "cruise"), "a loach shines")
	t.check(not FishTiming.nocturnal_eyes("guppy", "cruise"), "a guppy does not")
	t.check(fish.contains("func _eye_shine_wants"), "the glint waits for night and the lamp")
	t.check(snow.contains("spark * moon"), "snow glints in moonlight")
	quit(t.finish())
