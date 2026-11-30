extends SceneTree

# BEAUTY_2000 0521 — smaller palettes keep both ends of each ramp.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_palette_size")
	var hexes: Array = []
	for i in 48:
		hexes.append("%02x" % i)
	var full: Array = AestheticsRuntime.reduce_ramps(hexes, 0)
	t.check(full.size() == 48, "a full palette is left alone")
	var small: Array = AestheticsRuntime.reduce_ramps(hexes, 16)
	t.check(small.size() == 16, "sixteen colours stay sixteen")
	t.check(String(small[0]) == "00", "the darkest step of the first ramp stays")
	t.check(small.has("07"), "the light end of the first ramp stays")
	var eight: Array = AestheticsRuntime.reduce_ramps(hexes, 8)
	t.check(eight.size() == 8, "eight colours stay eight")
	var panel: String = FileAccess.get_file_as_string("res://scripts/render_panel.gd")
	t.check(panel.contains("48 colours") and panel.contains("8 colours"), "the panel offers the sizes")
	quit(t.finish())
