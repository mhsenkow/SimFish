# Small, atomic shelf photos. A failed write keeps the last usable image.
extends RefCounted

static func load_image(path: String) -> Image:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	# Reject truncated/non-PNG files quietly before invoking the decoder.
	if bytes.size() < 33 or bytes.slice(0, 8) != PackedByteArray([137, 80, 78, 71, 13, 10, 26, 10]):
		return null
	var img := Image.new()
	if img.load_png_from_buffer(bytes) != OK or img.is_empty():
		return null
	return img

static func save_image(source: Image, path: String) -> Error:
	if source == null or source.is_empty() or path.is_empty():
		return ERR_INVALID_PARAMETER
	var err: Error = DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	# Never resize the shared readback image: other photo consumers may use it.
	var img: Image = source.duplicate()
	img.resize(480, maxi(1, roundi(float(img.get_height()) * 480.0 / img.get_width())), Image.INTERPOLATE_BILINEAR)
	var pending: String = path + ".pending.png"
	err = img.save_png(pending)
	if err == OK:
		err = DirAccess.rename_absolute(pending, path)
	if err != OK and FileAccess.file_exists(pending):
		DirAccess.remove_absolute(pending)
	return err

# An honest illustration for older visited tanks whose photo is unavailable.
# No World boot, save mutation, per-frame shader or heavyweight JSON parsing.
static func water_colors_from_config(path: String) -> Dictionary:
	var colors := {
		"top": Color("25434b"),
		"bottom": Color("111c26"),
		"set": false,
	}
	if path.is_empty() or not FileAccess.file_exists(path):
		return colors
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return colors
	var preset_id: String = String(cfg.get_value("water", "preset", ""))
	var shallow: Color = Color("25434b")
	var deep: Color = Color("111c26")
	if preset_id == "custom":
		var top_v: Variant = cfg.get_value("water", "custom_shallow", shallow)
		var deep_v: Variant = cfg.get_value("water", "custom_deep", deep)
		if top_v is Color:
			shallow = top_v
		if deep_v is Color:
			deep = deep_v
		colors["set"] = true
	elif not preset_id.is_empty() and WorldAtmosphere.WATER_PRESETS.has(preset_id):
		var preset: Dictionary = WorldAtmosphere.WATER_PRESETS[preset_id]
		shallow = preset["shallow_color"]
		deep = preset["deep_color"]
		colors["set"] = true
	colors["top"] = shallow
	colors["bottom"] = deep
	return colors


static func illustration(slot: int, water: Color = Color("25434b")) -> Image:
	var img := Image.create(480, 270, false, Image.FORMAT_RGB8)
	img.fill(Color("111c26"))
	img.fill_rect(Rect2i(24, 25, 432, 215), water)
	# Step the light down in broad bands. A broken reflection sits above
	# the opening between the taller stands.
	for band in 6:
		var tint := water.darkened(band * 0.085)
		img.fill_rect(Rect2i(26, 31 + band * 31, 428, 31), tint)
		if band < 4:
			img.fill_rect(Rect2i(149 - band * 12, 31 + band * 31, 183, 31),
				tint.lerp(Color("a1efdc"), 0.16 - band * 0.04))
	img.fill_rect(Rect2i(26, 26, 428, 5), water.lightened(0.3))
	img.fill_rect(Rect2i(155, 26, 110, 4), Color("bde8de"))
	img.fill_rect(Rect2i(284, 31, 46, 3), Color("89cfc5"))
	var bed: Color = Color("4e5140")
	if water != Color("25434b"):
		bed = water.darkened(0.42)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(slot) * 7919 + 83
	# Short, brighter foreground leaves overlap the back row.
	for i in 18:
		var x: int = 49 + (i % 9) * 47 + rng.randi_range(-5, 5)
		var flank: float = absf(x - 240.0) / 200.0
		var h: int = rng.randi_range(40, 75) + roundi(flank * 82)
		var green := Color("387364").lerp(water, 0.26)
		if i >= 9:
			h = roundi(h * 0.55)
			green = Color("53845e") if i % 2 == 0 else Color("749854")
		img.fill_rect(Rect2i(x, 217 - h, 4, h), green.darkened(0.2))
		for j in range(0, h, 14):
			var left: bool = j % 28 == 0
			var y: int = 217 - h + j
			img.fill_rect(Rect2i(x - 10 if left else x, y, 14, 6), green)
			img.fill_rect(Rect2i(x - 16 if left else x + 9, y - 5, 11, 6), green.lightened(0.20))
	img.fill_rect(Rect2i(26, 216, 428, 22), bed.darkened(0.35))
	for patch in 20:
		var x: int = 30 + 21 * patch
		var y: int = 213 - rng.randi_range(0, 5)
		img.fill_rect(Rect2i(x, y, 21, 222 - y), bed)
		img.fill_rect(Rect2i(x + 3, y, 8, 3), bed.lightened(0.28))
	# Stagger two ranks so even the smallest card keeps each tail visible.
	for i in 8:
		var x: int = 114 + 68 * (i % 4) + (35 if i >= 4 else 0) + rng.randi_range(-9, 9)
		var y: int = (95 if i < 4 else 141) + rng.randi_range(-13, 13) - 4 * (i % 4)
		var fish := Color("f0a75e") if i < 4 else Color("71c7ce")
		var fin := fish.darkened(0.25)
		img.fill_rect(Rect2i(x - 10, y - 4, 5, 16), fin)
		img.fill_rect(Rect2i(x - 5, y, 8, 8), fin)
		img.fill_rect(Rect2i(x + 6, y - 6, 7, 5), fin)
		img.fill_rect(Rect2i(x + 4, y - 3, 17, 14), fish)
		img.fill_rect(Rect2i(x, y, 25, 8), fish)
		img.fill_rect(Rect2i(x + 5, y + 5, 15, 4), fish.lightened(0.55))
		img.fill_rect(Rect2i(x + 17, y, 4, 4), Color("192a30"))
	return img
