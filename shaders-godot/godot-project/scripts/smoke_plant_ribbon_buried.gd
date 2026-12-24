extends SceneTree

# PA-B08 / A11 / A07 — Vallisneria species twist + buried arched stolons.
#   * spiralis corkscrew > nana flatness band
#   * buried runner voxels sit under the crown; midpoint arcs above ends
#   * dwarf sag drops has_plantlets; tip corm swell; genome round-trips

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")
const V: float = Plant.VOXEL_SIZE


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_ribbon_buried")
	var host := Node3D.new()
	host.name = "RibbonBuriedHost"
	root.add_child(host)

	_check_species_twist(t, host)
	_check_library_twist(t, host)
	_check_buried_arched_runner(t, host)
	_check_sag_identity(t, host)
	_check_genome_round_trip(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.water_surface_y = 6.5
	var height: int = int(params.get("height", 12))
	var init_params: Dictionary = params.duplicate()
	init_params.erase("height")
	p.init(maxi(1, height), init_params)
	return p


func _blade_twist_deg(p: Plant) -> float:
	var best: float = 0.0
	for i in mini(p._leaf_groups.size(), p._leaf_states.size()):
		if not (p._leaf_states[i] as Dictionary).has("rb_seed"):
			continue
		var grp: Array = p._leaf_groups[i]
		if grp.size() < 6:
			continue
		var base: VoxelBatch.Handle = grp[1]
		var w0: Vector3 = base.transform.basis.x.normalized()
		for k in range(2, grp.size()):
			var hk: VoxelBatch.Handle = grp[k]
			if hk.transform.basis.y.normalized().y < 0.75:
				break
			best = maxf(best, rad_to_deg(w0.angle_to(hk.transform.basis.x.normalized())))
	return best


func _check_species_twist(t: TestSupport.Suite, host: Node3D) -> void:
	var spiralis: Plant = _make(host, {
		"leaf_form": "ribbon", "max_height": 26, "leaf_length": 20,
		"species_id": "vallisneria_spiralis", "blade_twist_turns": 0.95,
		"surface_pooling": true, "asymmetry_seed": 4242, "height": 18,
	})
	var nana: Plant = _make(host, {
		"leaf_form": "ribbon", "max_height": 22, "leaf_length": 16,
		"species_id": "vallisneria_nana", "blade_twist_turns": 0.22,
		"surface_pooling": true, "asymmetry_seed": 4242, "height": 18,
	})
	var twist_s: float = _blade_twist_deg(spiralis)
	var twist_n: float = _blade_twist_deg(nana)
	t.check(twist_s > twist_n + 12.0,
		"spiralis twist (%.1f°) exceeds nana (%.1f°) by a species band" % [twist_s, twist_n])
	t.in_range(spiralis.blade_twist_turns, 0.9, 1.1, "spiralis genome twist")
	t.in_range(nana.blade_twist_turns, 0.15, 0.30, "nana genome twist")
	spiralis.queue_free()
	nana.queue_free()


func _check_library_twist(t: TestSupport.Suite, host: Node3D) -> void:
	# I44 — library / enrich path must deliver Val corkscrew without a manual
	# blade_twist_turns override (jungle spawn + sid-only init).
	var by_id: Dictionary = RealSpeciesLibrary.by_id()
	for sid in ["vallisneria_spiralis", "vallisneria_nana"]:
		t.check(by_id.has(sid), "%s library entry" % sid)
		if not by_id.has(sid):
			continue
		var entry: Dictionary = by_id[sid]
		var g: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
		t.check(float(g.get("blade_twist_turns", -1.0)) >= 0.0,
			"%s library pins blade_twist_turns" % sid)
		g["species_id"] = sid
		g["asymmetry_seed"] = 4242
		g["height"] = 16
		var p: Plant = _make(host, g)
		if sid == "vallisneria_spiralis":
			t.in_range(p.blade_twist_turns, 0.9, 1.1, "library spiralis twist")
		else:
			t.in_range(p.blade_twist_turns, 0.15, 0.30, "library nana twist")
		p.queue_free()
	# Enrich fallback when only species_id is known (no library genome merge).
	var bare: Plant = _make(host, {
		"species_id": "vallisneria_spiralis", "leaf_form": "ribbon",
		"max_height": 20, "height": 12, "asymmetry_seed": 5,
	})
	t.in_range(bare.blade_twist_turns, 0.9, 1.1, "enrich sid spiralis twist")
	bare.queue_free()
	var sag: Plant = _make(host, {
		"species_id": "dwarf_sag", "leaf_form": "ribbon", "is_carpet": true,
		"max_height": 4, "height": 3, "asymmetry_seed": 6,
	})
	t.in_range(sag.blade_twist_turns, 0.0, 0.12, "enrich sag flat twist")
	sag.queue_free()


func _check_buried_arched_runner(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {
		"leaf_form": "ribbon", "max_height": 26, "leaf_length": 20,
		"species_id": "vallisneria_spiralis", "stolon_habit": "buried",
		"blade_twist_turns": 0.95, "surface_pooling": true,
		"asymmetry_seed": 77, "height": 14,
	})
	t.check(p._stolon_is_buried(), "vallisneria stolons are buried")
	p._begin_runner()
	t.check(p._runner_origin.y < -V * 0.35,
		"runner origin under crown (y=%.3f)" % p._runner_origin.y)
	t.check(p._runner_target.y < -V * 0.35, "runner tip under crown")
	t.check(not p._runner_segment_descs.is_empty(), "arched descriptors prepared")
	# Force-complete the chain.
	p._runner_progress = float(Plant.RUNNER_VOXEL_COUNT)
	p._advance_runner(0.0)
	t.check(p._runner_handles.size() >= 3,
		"buried runner baked %d handles" % p._runner_handles.size())
	if p._runner_segment_descs.size() >= 3:
		var y0: float = (p._runner_segment_descs[0]["xform"] as Transform3D).origin.y
		var mid_i: int = p._runner_segment_descs.size() >> 1
		var y_mid: float = (p._runner_segment_descs[mid_i]["xform"] as Transform3D).origin.y
		var y_end: float = (p._runner_segment_descs[p._runner_segment_descs.size() - 1]["xform"] as Transform3D).origin.y
		t.check(y0 < 0.0 and y_end < 0.0,
			"runner ends stay buried (%.3f / %.3f)" % [y0, y_end])
		t.check(y_mid > y0 + V * 0.05 and y_mid > y_end + V * 0.05,
			"arched midpoint above ends (mid=%.3f)" % y_mid)
	var surface: Plant = _make(host, {
		"leaf_form": "ribbon", "max_height": 20, "stolon_habit": "surface",
		"species_id": "test_surface_ribbon", "height": 12, "asymmetry_seed": 3,
	})
	t.check(not surface._stolon_is_buried(), "surface habit is not buried")
	surface._begin_runner()
	t.approx(surface._runner_origin.y, 0.0, "surface runner y≈0", 0.001)
	surface.queue_free()
	p.queue_free()


func _check_sag_identity(t: TestSupport.Suite, host: Node3D) -> void:
	var entry: Variant = RealSpeciesLibrary.by_id().get("dwarf_sag", {})
	t.check(entry is Dictionary and not (entry as Dictionary).is_empty(),
		"dwarf_sag library entry exists")
	if entry is Dictionary:
		var g: Dictionary = (entry as Dictionary).get("genome", {})
		t.check(not bool(g.get("has_plantlets", true)),
			"sag no longer claims fern plantlets")
		t.equals(String(g.get("stolon_habit", "")), "buried", "sag buried habit")
	var sag: Plant = _make(host, {
		"leaf_form": "ribbon", "max_height": 4, "leaf_length": 4,
		"species_id": "dwarf_sag", "is_carpet": true, "has_plantlets": false,
		"stolon_habit": "buried", "height": 3, "asymmetry_seed": 9,
	})
	t.check(sag._stolon_is_buried(), "live sag stolons buried")
	t.check(not sag._fern_plantlet_drift_eligible(), "sag not fern-drift eligible")
	sag._begin_runner()
	t.check(not sag._runner_segment_descs.is_empty(), "sag runner descriptors")
	if not sag._runner_segment_descs.is_empty():
		var last: Dictionary = sag._runner_segment_descs[sag._runner_segment_descs.size() - 1]
		var xf: Transform3D = last["xform"]
		var tip_w: float = xf.basis.x.length()
		t.check(tip_w >= V * 0.50, "sag runner tip has a corm swell (w=%.3f)" % tip_w)
	sag.queue_free()


func _check_genome_round_trip(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {
		"leaf_form": "ribbon", "species_id": "vallisneria_spiralis",
		"blade_twist_turns": 0.95, "stolon_habit": "buried",
		"surface_pooling": true, "height": 10, "asymmetry_seed": 11,
	})
	var g: Dictionary = PlantGenome.from_plant(p)
	t.approx(float(g.get("blade_twist_turns", -9.0)), 0.95, "twist save", 0.001)
	t.equals(String(g.get("stolon_habit", "")), "buried", "habit save")
	var p2: Plant = _make(host, {"height": 1})
	PlantGenome.apply_to_plant(p2, g)
	t.approx(p2.blade_twist_turns, 0.95, "twist reload", 0.001)
	t.equals(p2.stolon_habit, "buried", "habit reload")
	p.queue_free()
	p2.queue_free()
