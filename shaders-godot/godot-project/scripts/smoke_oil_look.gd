extends SceneTree

# BEAUTY_2000 0482 — oil paint has a little relief.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_oil_look")
	var finish: String = FileAccess.get_file_as_string("res://shaders/look_oil_finish.gdshader")
	t.check(finish.contains("0.06"), "the relief light is six percent")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_oil.gdshader")
	t.check(src.contains("fauna_like"), "fish get smaller strokes")
	t.check(src.contains("weave"), "thin paint shows the canvas")
	t.check(src.contains("normalize(flow)"), "water strokes follow the current")
	t.check(src.contains("0.28, 0.14, 0.06"), "darks are a warm glaze")
	t.check(src.contains("step(0.92, l)"), "the brightest paint is a flat slab")
	t.check(src.contains("photo_marks"), "photo mode can add a varnish band")
	t.check(src.contains("0.175"), "broken colour shifts about ten degrees")
	var look: Dictionary = RenderLook.entry("oil")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("impressionist"), "impressionist is a preset")
	t.check(RenderLook.uses_finish_pass("oil"), "relief has a finish pass")
	quit(t.finish())
