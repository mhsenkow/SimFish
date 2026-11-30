extends SceneTree

# BEAUTY_2000 0532 — sharp bilinear is an option and stays off by default.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_sharp_upscale")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var upscale_mode: String = \"\""), "sharp upscale defaults off")
	t.check(cfg.contains("\"upscale_mode\", upscale_mode"), "the mode is saved")
	var inc: String = FileAccess.get_file_as_string("res://shaders/display_sharp.gdshaderinc")
	t.check(inc.contains("sharp_src.x < 1.0"), "a zero source size leaves the sample alone")
	var shader: String = FileAccess.get_file_as_string("res://shaders/display_sharp.gdshader")
	t.check(shader.contains("sharp_uv(UV)"), "the display shader samples through the sharp uv")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("== \"sharp\""), "only the sharp mode attaches it")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("Sharp bilinear upscale"), "the pixel panel offers the option")
	quit(t.finish())
