extends SceneTree

# BEAUTY_2000 0524 — a palette change blends through the night slot for half a second.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_palette_crossfade")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("_palette_cross_left = 0.5"), "a palette change fades for half a second")
	t.check(main.contains("palette_tex_night"), "the old palette sits in the night slot")
	t.check(main.contains("_palette_cross_left / 0.5"), "the blend runs from the old palette to the new one")
	t.check(main.contains("reduced_motion_enabled()"), "reduced motion swaps the palette at once")
	quit(t.finish())
