extends SceneTree

# BEAUTY_2000 0259 — a shrimp tail-flip puffs its body colour; a snail leaves none.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_inverts")
	var shrimp: String = FileAccess.get_file_as_string("res://scripts/shrimp.gd")
	var at := shrimp.find("stamp_pigment(global_position - heading * 0.12, 0.08, base_color, 0.08)")
	var window := shrimp.substr(maxi(at - 280, 0), 400)
	t.check(at >= 0, "a tail flip stamps a tiny puff")
	t.check(window.contains("if tail_flip"), "the puff only happens on a flip")
	t.check(window.contains("base_color, 0.08"), "the puff is the shrimp's body colour")
	var snail: String = FileAccess.get_file_as_string("res://scripts/snail.gd")
	t.check(not snail.contains("stamp_pigment"), "snails stamp nothing")
	quit(t.finish())
