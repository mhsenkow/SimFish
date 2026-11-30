extends SceneTree

# Every library species builds a body, keeps a visible base colour, and has a
# hue distance from the others. Close pairs are printed, including under each
# colour-blind palette. Flags are reported; they do not fail the build.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_species_identity")
	var host := Node3D.new()
	root.add_child(host)
	var cfg: Node = root.get_node("TankConfig")
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var keys: Array = lib.keys()
	keys.sort()
	t.check(keys.size() >= 21, "library has the core species and the shelf")
	var hues: PackedFloat32Array = PackedFloat32Array()
	var sats: PackedFloat32Array = PackedFloat32Array()
	var names: PackedStringArray = PackedStringArray()
	for key in keys:
		var entry: Dictionary = lib[key]
		var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		genome["id"] = "identity_%s" % String(key)
		var fish := Fish.new()
		fish.set_process(false)
		fish.set_physics_process(false)
		host.add_child(fish)
		fish.init_genome(genome)
		var body_ok: bool = fish.get("_body_mid_pivot") != null or fish.get_child_count() > 0
		t.check(body_ok, "%s builds a body" % String(key))
		var base: Color = fish.base_color
		t.check(base.get_luminance() > 0.02, "%s base is not black (luma %.3f)" % [String(key), base.get_luminance()])
		var sig: Color = _genome_color(genome, "base_color", base)
		names.append(String(key))
		hues.append(sig.h)
		sats.append(sig.s)
		fish.queue_free()
	var close: int = _flag_pairs(names, hues, sats, "none", 0.035)
	print("[species_identity] pairs_under_0.035=%d species=%d" % [close, names.size()])
	t.check(names.size() == keys.size(), "hue metric covers every built species")
	for mode in ["protan", "deutan", "tritan"]:
		var shifted_h: PackedFloat32Array = PackedFloat32Array()
		var shifted_s: PackedFloat32Array = PackedFloat32Array()
		for i in names.size():
			var c: Color = Color.from_hsv(hues[i], sats[i], 0.6)
			var mapped: Color = _colorblind(c, mode)
			shifted_h.append(mapped.h)
			shifted_s.append(mapped.s)
		var collapsed: int = _flag_pairs(names, shifted_h, shifted_s, mode, 0.035)
		print("[species_identity] colorblind=%s pairs_under_0.035=%d" % [mode, collapsed])
		t.check(collapsed >= 0, "colour-blind metric ran for %s" % mode)
	quit(t.finish())


func _genome_color(genome: Dictionary, key: String, fallback: Color) -> Color:
	var raw: Variant = genome.get(key, fallback)
	if raw is Color:
		return raw
	return fallback


func _colorblind(c: Color, mode: String) -> Color:
	var hexes: Array = AestheticsRuntime.remap_palette_hexes([c.to_html(false)], mode)
	if hexes.is_empty():
		return c
	return Color.from_string("#" + String(hexes[0]), c)


func _hue_distance(a: float, b: float) -> float:
	return absf(fposmod(a - b + 0.5, 1.0) - 0.5)


func _flag_pairs(names: PackedStringArray, hues: PackedFloat32Array, sats: PackedFloat32Array,
		mode: String, limit: float) -> int:
	var close: int = 0
	var printed: int = 0
	for i in names.size():
		if sats[i] < 0.18:
			continue
		for j in range(i + 1, names.size()):
			if sats[j] < 0.18:
				continue
			var d: float = _hue_distance(hues[i], hues[j])
			if d >= limit:
				continue
			close += 1
			if printed < 8:
				print("[species_identity] flag %s %s vs %s hue_d=%.3f" % [mode, names[i], names[j], d])
				printed += 1
	return close
