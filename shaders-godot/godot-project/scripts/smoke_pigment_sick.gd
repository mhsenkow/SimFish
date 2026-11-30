extends SceneTree

# BEAUTY_2000 0260 — a fish under 40% health stamps a thin grey-green.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_sick")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("energy < 0.4")
	var window := src.substr(at, 220)
	t.check(at >= 0, "sickness is below 40% health")
	t.check(window.contains("ink = Color(0.45, 0.52, 0.42)"), "the trail is a thin grey-green")
	t.check(window.contains("elif fin_length_factor > 1.3"), "a healthy long fin still uses its tail colour")
	quit(t.finish())
