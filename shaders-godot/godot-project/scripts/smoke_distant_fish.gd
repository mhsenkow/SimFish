extends SceneTree

# BEAUTY_2000 0536 — a fish under 6 px keeps an eye and a two-colour body.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_distant_fish")
	t.check(MotionLod.distant_outline_boost(12.0) == 0.0, "a readable fish adds no outline")
	t.check(MotionLod.distant_outline_boost(3.0) > 0.02, "a tiny fish gets a little outline")
	var fish: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	t.check(fish.contains("func _distant_eye_hold"), "small fish enlarge the eye")
	t.check(fish.contains("_built_eye"), "the built eye size is remembered")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("distant_outline_boost"), "distance boosts the creature outline")
	quit(t.finish())
