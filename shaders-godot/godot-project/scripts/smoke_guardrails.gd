extends SceneTree

# BEAUTY_2000 1953 — quality steps down in a known order.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_guardrails")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	var ladder_at: int = main_src.find("ADAPTIVE_LADDER")
	var ladder: String = main_src.substr(ladder_at, 180)
	var finish: int = ladder.find("finish_pass")
	var pigment: int = ladder.find("pigment_field")
	var lite: int = ladder.find("lite_look")
	var potato: int = ladder.find("pixel_potato")
	t.check(finish >= 0 and pigment > finish and lite > pigment and potato > lite,
		"the ladder is finish, pigment, lite, potato")
	t.check(main_src.contains("warm_passes"), "looks are warmed with the shaders")
	var saver_at: int = main_src.find("func _apply_battery_saver_visuals")
	var saver: String = main_src.substr(saver_at, 700)
	t.check(saver.find("bloom_strength") < saver.find("look_id !="),
		"battery saver drops the finish pass before it returns")
	t.check(main_src.contains("calm_mode"), "calm mode is a switch")
	t.check(main_src.contains("stir_easy"), "stirring does not require holding Ctrl")
	var look_src: String = FileAccess.get_file_as_string("res://scripts/render_look.gd")
	t.check(look_src.contains("func warm_passes"), "each look pass can be loaded ahead")
	quit(t.finish())
