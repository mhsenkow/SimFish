extends SceneTree

# PA-B02 — stem library phyllotaxis pins + 3-whorl slot honesty.
# Slot-aware yaw contract (A15) and taxon pins (A04 / A05 / A15).

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_stem_phyllotaxis")
	var host := Node3D.new()
	host.name = "StemPhylloHost"
	root.add_child(host)

	# ---- Slot-aware yaw math -------------------------------------------------
	var whorled: Plant = _make(host, {
		"leaf_form": "lance", "whorled_leaves": true, "whorl_count": 3,
		"asymmetry_seed": 99,
	})
	t.check(whorled.phyllotaxis == Plant.PHYLLO_WHORLED, "whorled lance resolves")
	t.check(not whorled._is_rosette, "whorled lance is not a rosette")
	t.equals(whorled._stem_leaf_slot_count(0.5), 3, "mid 3-whorl slot count")
	t.equals(whorled._stem_leaf_slot_count(0.90), 3, "tip 3-whorl stays honest")
	var sector: float = TAU / 3.0
	var node_step: float = _wrap(
		whorled._phyllotaxis_base_yaw(1) - whorled._phyllotaxis_base_yaw(0))
	t.check(absf(absf(node_step) - sector * 0.5) < 0.01,
		"whorl node advance is half-sector (got %.3f)" % node_step)
	whorled.free()

	var forced: Plant = _make(host, {
		"leaf_form": "oval", "phyllotaxis": Plant.PHYLLO_DECUSSATE,
		"asymmetry_seed": 3,
	})
	t.check(forced.phyllotaxis == Plant.PHYLLO_DECUSSATE, "explicit decussate wins")
	t.equals(forced._stem_leaf_slot_count(0.5), 2, "decussate opposite-pair slots")
	t.check(absf(absf(_wrap(forced._phyllotaxis_base_yaw(1)
			- forced._phyllotaxis_base_yaw(0)))) < 0.01,
		"decussate pair nodes share base yaw")
	t.check(absf(absf(_wrap(forced._phyllotaxis_base_yaw(2)
			- forced._phyllotaxis_base_yaw(0))) - PI * 0.5) < 0.01,
		"decussate rotates 90° between pairs")
	forced.free()

	var dense: Plant = _make(host, {
		"leaf_form": "lance", "phyllotaxis": "whorled", "whorl_count": 4,
		"whorled_leaves": true, "asymmetry_seed": 11,
	})
	t.equals(dense._stem_leaf_slot_count(0.90), 5, "4-whorl lance tip densifies")
	t.equals(dense._stem_leaf_slot_count(0.50), 4, "4-whorl lance mid stays 4")
	dense.free()

	# ---- Library pins --------------------------------------------------------
	var by: Dictionary = RealSpeciesLibrary.by_id()
	var whorled_pins: Dictionary = {
		"rotala_rotundifolia": 3, "rotala_hra": 3, "rotala_macrandra": 4, "elodea": 3,
	}
	for sid in whorled_pins.keys():
		var entry: Dictionary = by.get(sid, {})
		t.check(not entry.is_empty(), "library has %s" % sid)
		var g: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		g["asymmetry_seed"] = 42
		var p: Plant = _make(host, g)
		t.check(p.phyllotaxis == Plant.PHYLLO_WHORLED,
			"%s → whorled (got %s)" % [sid, p.phyllotaxis])
		t.equals(p.whorl_count, int(whorled_pins[sid]), "%s whorl_count" % sid)
		if int(whorled_pins[sid]) == 3 and String(g.get("leaf_form", "")) == "lance":
			t.equals(p._stem_leaf_slot_count(0.90), 3, "%s tip slot honesty" % sid)
		p.free()

	var decussate_pins: Array[String] = [
		"ludwigia_repens", "ludwigia_super_red", "ludwigia_rubin",
		"bacopa_caroliniana", "micranthemum_umbrosum", "lobelia_cardinalis",
		"alternanthera_reineckii", "alternanthera_reineckii_mini",
		"hygrophila_pinnatifida", "staurogyne_repens",
	]
	for sid2 in decussate_pins:
		var entry2: Dictionary = by.get(sid2, {})
		t.check(not entry2.is_empty(), "library has %s" % sid2)
		var g2: Dictionary = (entry2.get("genome", {}) as Dictionary).duplicate(true)
		g2["asymmetry_seed"] = 77
		if sid2 == "hygrophila_pinnatifida":
			g2["is_epiphyte"] = false
		var p2: Plant = _make(host, g2)
		t.check(p2.phyllotaxis == Plant.PHYLLO_DECUSSATE,
			"%s → decussate (got %s)" % [sid2, p2.phyllotaxis])
		if not p2._is_rosette:
			t.equals(p2._stem_leaf_slot_count(0.5), 2, "%s pair slots" % sid2)
		p2.free()

	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(1, params)
	return p


func _wrap(a: float) -> float:
	return wrapf(a, -PI, PI)
