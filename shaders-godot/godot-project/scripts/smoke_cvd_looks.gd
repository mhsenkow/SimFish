extends SceneTree

# BEAUTY_2000 0046 — painterly looks can remap the whole frame.
# BEAUTY_2000 1963 — the same remap is available under each of those looks.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_cvd_looks")
	var ident: Array = AestheticsRuntime.cvd_rows("none")
	var deutan: Array = AestheticsRuntime.cvd_rows("deutan")
	t.check((ident[0] as Vector3).is_equal_approx(Vector3(1, 0, 0)), "off is identity")
	t.check((deutan[0] as Vector3).x < 0.5, "deuteranopia shifts red")
	var names: Array[String] = [
		"look_watercolor.gdshader", "look_ink.gdshader", "look_gouache.gdshader",
		"look_woodblock.gdshader", "look_pastel.gdshader", "look_storybook.gdshader",
		"look_lantern.gdshader", "look_oil.gdshader", "look_cyanotype.gdshader",
		"look_stained_glass.gdshader", "look_watercolor_lite.gdshader",
	]
	for name in names:
		var src: String = FileAccess.get_file_as_string("res://shaders/" + name)
		t.check(src.contains("apply_cvd("), name + " remaps the frame")
	var pixel: String = FileAccess.get_file_as_string("res://shaders/palette_quantize.gdshader")
	t.check(not pixel.contains("apply_cvd("), "pixel keeps its own palette remap")
	quit(t.finish())
