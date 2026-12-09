extends SceneTree

const _TS = preload("res://scripts/test_support.gd")


func _init() -> void:
	var t := _TS.Suite.new("smoke_palette_bypass")
	var sh := load("res://shaders/palette_bypass.gdshader") as Shader
	t.check(sh != null, "palette_bypass.gdshader loads")
	if sh != null:
		var ulist := sh.get_shader_uniform_list()
		var names: Dictionary = {}
		for u in ulist:
			names[String(u.get("name", ""))] = true
		t.check(names.has("palette_tint"), "exposes palette_tint")
		t.check(names.has("vignette_strength"), "exposes vignette_strength")
		t.check(names.has("film_grain_strength"), "exposes film_grain_strength")
		t.check(names.has("cvd_row0"), "exposes cvd_row0")
		t.check(not names.has("palette_tex"), "does not quantize against palette_tex")
	var src := FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(src.contains("palette_bypass.gdshader"), "main.gd wires palette_bypass.gdshader")
	t.check(src.contains("palette_enabled"), "main.gd checks palette_enabled")
	quit(t.finish())
