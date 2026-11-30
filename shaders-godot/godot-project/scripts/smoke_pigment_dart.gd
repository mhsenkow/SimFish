extends SceneTree

# BEAUTY_2000 0254 — a burst or startle stamps three times along the path.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_dart")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("stamp_pigment")
	var window := src.substr(maxi(at - 400, 0), 1400)
	t.check(window.contains("burst_remaining > 0.0 or _startle_remaining > 0.0"),
		"darts are bursts and startles")
	t.check(window.contains("stamp_pigment(global_position, 0.28, base_color, 0.15)"),
		"the head of the dart is strength 0.15")
	t.check(window.contains("stamp_pigment(global_position - back * 0.4, 0.22, base_color, 0.15)"),
		"the middle of the path is stamped")
	t.check(window.contains("stamp_pigment(global_position - back * 0.8, 0.16, base_color, 0.15)"),
		"the tail of the path is stamped")
	t.check(window.contains("stamp_pigment(global_position, 0.28, base_color, 0.05)"),
		"a calm swim still leaves the light trace")
	quit(t.finish())
