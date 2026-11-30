extends SceneTree

# BEAUTY_2000 0255 — long fins stamp their tail colour.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_fins")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("fin_length_factor > 1.3")
	var window := src.substr(maxi(at - 200, 0), 900)
	t.check(at >= 0, "long fins are detected")
	t.check(window.contains("_tail_color_set"), "an unset tail does not stamp black")
	t.check(window.contains("ink = tail_color"), "long fins stamp the tail colour")
	t.check(window.contains("var ink := base_color"), "short fins keep the body colour")
	quit(t.finish())
