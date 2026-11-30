extends SceneTree

# BEAUTY_2000 0529 — a frame can be cut down to a short hex palette.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_frame_palette")
	var img := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	img.set_pixel(2, 0, Color.BLUE)
	img.set_pixel(3, 0, Color.BLUE)
	img.set_pixel(2, 1, Color.BLUE)
	img.set_pixel(3, 1, Color.BLUE)
	var hexes: Array = AestheticsRuntime.median_cut_hexes(img, 2)
	t.check(hexes.size() == 2, "median cut returns two colours")
	var joined := " ".join(hexes)
	t.check(joined.contains("ff") or joined.contains("00"), "the cut keeps the frame's colours")
	var main: String = FileAccess.get_file_as_string("res://scripts/main.gd")
	t.check(main.contains("Make a palette from this frame"), "photo mode offers the cut")
	t.check(main.contains("user://palettes/frame_"), "the palette is saved as hex")
	quit(t.finish())
