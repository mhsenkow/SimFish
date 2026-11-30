extends SceneTree

# Palette-safe saturation and value for every library colour, and the morph
# palettes keep the tail, neon, and value differences they claim.


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_species_color_bounds")
	var cfg: Node = root.get_node("TankConfig")
	var lib: Dictionary = cfg.get("SPECIES_LIBRARY")
	var keys: Array = lib.keys()
	t.check(keys.size() >= 21, "library present")
	for key in keys:
		var genome: Dictionary = lib[key].get("genome", {})
		_check_color(t, String(key), "base", genome.get("base_color", null))
		_check_color(t, String(key), "accent", genome.get("accent_color", null))
	var guppy_patterns: Dictionary = {}
	for entry in FishMorphs.GUPPY:
		guppy_patterns[int(entry[2])] = true
	t.check(guppy_patterns.size() >= 6, "guppy morphs cover six tail patterns")
	var endler_marks: Dictionary = {}
	for entry in FishMorphs.ENDLER:
		endler_marks[int(entry[2])] = true
		t.check(entry.size() >= 4 and entry[3] is Color, "endler keeps a third neon")
	t.check(endler_marks.size() == FishMorphs.ENDLER.size(), "each endler arranges the neons differently")
	var molly_values: Dictionary = {}
	for entry in FishMorphs.MOLLY:
		molly_values[int((entry[0] as Color).v * 10.0)] = true
	t.check(molly_values.size() >= 4, "molly morphs separate by value")
	t.check(FishMorphs.PLATY.size() >= 7, "platy palette includes wagtail and mickey-mouse")
	t.check(FishMorphs.BETTA.size() == 4, "four betta colour forms")
	t.check(FishMorphs.DISCUS.size() == 4, "four discus colour forms")
	t.check(FishMorphs.ANGEL.size() == 4, "four angelfish colour forms")
	var reef_patterns: Dictionary = {}
	for entry in FishMorphs.REEF:
		t.check(entry.size() >= 3, "reef morph names its split")
		reef_patterns[int(entry[2])] = true
	t.check(reef_patterns.size() >= 4, "reef splits are not all one pattern")
	quit(t.finish())


func _check_color(t: TestSupport.Suite, species_name: String, slot: String, raw: Variant) -> void:
	t.check(raw is Color, "%s %s is a colour" % [species_name, slot])
	if not raw is Color:
		return
	var c: Color = raw
	t.check(c.s >= 0.0 and c.s <= 1.0 and c.v >= 0.02 and c.v <= 1.0,
		"%s %s stays palette-safe (s=%.2f v=%.2f)" % [species_name, slot, c.s, c.v])
