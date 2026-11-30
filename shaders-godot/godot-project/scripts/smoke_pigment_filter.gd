extends SceneTree

# BEAUTY_2000 0265 — the filter jet leaves a faint cool tint where the current starts.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_filter")
	var src: String = FileAccess.get_file_as_string("res://scripts/world.gd")
	var emit := src.substr(src.find("func _emit_filter_outflow"), 1400)
	t.check(emit.contains("_arm_filter_jet(spout_end)"), "the outflow arms the jet tint")
	var stamp := src.substr(src.find("func _stamp_filter_jet"), 200)
	t.check(stamp.contains("stamp_pigment(_pigment_jet_pos, 0.22, Color(0.55, 0.72, 0.82), 0.05)"),
		"the jet is a faint cool tint")
	var tick := src.substr(src.find("func _tick_filter_jet"), 240)
	t.check(tick.contains("_filter_jet_t = 1.0"), "the tint is refreshed once a second")
	quit(t.finish())
