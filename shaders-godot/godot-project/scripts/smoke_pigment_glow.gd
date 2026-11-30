extends SceneTree

# BEAUTY_2000 0258 — a glowing fish lifts the paper at night.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pigment_glow")
	var src: String = FileAccess.get_file_as_string("res://scripts/fish.gd")
	var at := src.find("_biolum_live > 0.02")
	var window := src.substr(maxi(at - 80, 0), 500)
	t.check(at >= 0, "glow stamps only while the fish is lit")
	t.check(window.contains("stamp_pigment(global_position, 0.22, Color(0.78, 0.86, 0.72), -0.14)"),
		"the stamp is negative density, a lifted pale trail")
	var look: String = FileAccess.get_file_as_string("res://shaders/look_watercolor.gdshader")
	t.check(look.contains("1.0 - emissive"), "a negative stamp stays bright at night")
	quit(t.finish())
