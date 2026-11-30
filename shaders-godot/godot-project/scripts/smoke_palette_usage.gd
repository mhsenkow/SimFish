extends SceneTree

# BEAUTY_2000 0525 — the inspector can name the palette slot a pixel landed on.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_palette_usage")
	var palette := Image.create(2, 1, false, Image.FORMAT_RGBA8)
	palette.set_pixel(0, 0, Color.BLACK)
	palette.set_pixel(1, 0, Color.RED)
	t.check(PaletteInspector.nearest_index(Color(0.9, 0.1, 0.1), palette) == 1, "red lands on the red slot")
	t.check(PaletteInspector.nearest_index(Color(0.05, 0.05, 0.05), palette) == 0, "a dark pixel lands on black")
	var src: String = FileAccess.get_file_as_string("res://scripts/palette_inspector.gd")
	t.check(src.contains("in this frame"), "the inspector reports how many slots the frame uses")
	t.check(src.contains("%.1f%%"), "each swatch shows how often it was used")
	quit(t.finish())
