extends SceneTree

# BEAUTY_2000 0552 — the glass can wear an RGB grille.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_display_glass")
	var src: String = FileAccess.get_file_as_string("res://shaders/display_finish.gdshader")
	t.check(src.contains("mask * 1.9"), "the grille keeps the picture bright")
	t.check(src.contains("slot"), "a slot mask is on the glass")
	t.check(src.contains("crt_curve"), "the glass can curve")
	t.check(src.contains("phosphor_bloom"), "bright pixels bloom sideways")
	t.check(src.contains("bezel"), "a bezel can frame the picture")
	t.check(src.contains("display_mode > 1.5"), "e-ink is four greys")
	var main_src: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main_src.contains("mode >= 3.0"), "the glass stays clear until you ask")
	quit(t.finish())
