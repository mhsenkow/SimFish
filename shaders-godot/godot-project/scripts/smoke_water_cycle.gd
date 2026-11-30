extends SceneTree

# BEAUTY_2000 0577 — water colours can cycle, and they stay still by default.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_water_cycle")
	var shader: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(shader.contains("uniform float water_cycle = -1.0"), "the cycle is off in the shader")
	t.check(shader.contains("chosen <= 2"), "only three water slots rotate")
	var cfg: String = FileAccess.get_file_as_string("res://scripts/tank_config.gd")
	t.check(cfg.contains("var water_palette_cycle: bool = false"), "the option defaults off")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_water_cycle_t < 0.4"), "the colours step every 0.4 s")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion keeps the water still")
	quit(t.finish())
