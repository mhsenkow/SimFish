extends SceneTree

# BEAUTY_2000 0442 — pastel reads as hatched chalk.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_pastel_look")
	var src: String = FileAccess.get_file_as_string("res://shaders/look_pastel.gdshader")
	t.check(src.contains("0.707"), "strokes hatch on a diagonal")
	t.check(src.contains("px * 3.0"), "highlights smudge by a few pixels")
	t.check(src.contains("0.07, 0.06, 0.05"), "the darkest chalk is charcoal")
	t.check(src.contains("normalize(flow)"), "water strokes follow the current")
	t.check(src.contains("vec2(0.0, 1.0)"), "plant strokes run vertical")
	t.check(src.contains("vec2(1.0, 0.0)"), "the bed strokes run horizontal")
	t.check(src.contains("far_sat"), "chalk dusts around saturated shapes")
	t.check(src.contains("paper_kind > 2.5"), "black paper is one of the sheets")
	t.check(src.contains("look_time * 4.0"), "the hatch reseeds four times a second")
	t.check(src.contains("motion_scale"), "reduced motion holds the hatch still")
	var look: Dictionary = RenderLook.entry("pastel")
	var presets: Dictionary = look.get("presets", {})
	t.check(presets.has("fixative"), "fixative is a preset")
	quit(t.finish())
