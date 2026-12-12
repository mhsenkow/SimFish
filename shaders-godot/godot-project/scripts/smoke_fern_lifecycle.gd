extends SceneTree

# PA-D04 / A10 I10.8 / A41 I41.7 — fern honesty gate.
# Enrich → REPRO_SPORE + never flower; no substrate stolon co-path;
# age-gated sori → tip plantlets on old Microsorum fronds.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_fern_lifecycle")
	var host := Node3D.new()
	host.name = "FernLifecycleHost"
	root.add_child(host)

	# ---- Genome enrich (I10.1 / I41.1) ----------------------------------------
	for sid in ["java_fern", "java_fern_windelov", "java_fern_trident",
			"microsorum_narrow", "bolbitis", "subwassertang"]:
		var g: Dictionary = PlantGenome.enrich({"species_id": sid, "leaf_form": "lobed"})
		t.check(String(g.repro_mode) == PlantGenome.REPRO_SPORE,
			"%s enrich → REPRO_SPORE (got %s)" % [sid, g.repro_mode])
		t.check(not bool(g.uses_flowering),
			"%s enrich → uses_flowering=false" % sid)
		t.check(PlantGenome.is_fern_guild(sid),
			"%s is_fern_guild" % sid)

	var moss_g: Dictionary = PlantGenome.enrich({"species_id": "java_moss"})
	t.check(String(moss_g.repro_mode) == PlantGenome.REPRO_SPORE
			and not bool(moss_g.uses_flowering),
		"java_moss also spore + never flower (shared I41.1 rail)")

	# Library category path (when stamped).
	var cat_g: Dictionary = PlantGenome.enrich({
		"species_id": "custom_epi", "category": "fern", "leaf_form": "pinnate"})
	t.check(String(cat_g.repro_mode) == PlantGenome.REPRO_SPORE
			and not bool(cat_g.uses_flowering),
		"category=fern forces spore + no flower without ferny sid")

	# ---- Live plant flowering gate (#546) ------------------------------------
	var fern: Plant = _make(host, {
		"species_id": "java_fern",
		"leaf_form": "lobed",
		"is_epiphyte": true,
		"has_plantlets": true,
		"max_height": 10,
		"asymmetry_seed": 3,  # (3 ^ 0) % 3 == 0 → tip plantlet on leaf 0
	})
	t.check(not fern.uses_flowering, "java_fern plant uses_flowering=false after init")
	t.check(fern.repro_mode == PlantGenome.REPRO_SPORE,
		"java_fern plant repro_mode is spore")
	fern._health_smooth = 1.0
	fern.uses_flowering = false
	fern._begin_flowering()
	t.check(fern.flower_stage == Plant.FlowerStage.NONE,
		"_begin_flowering refused for fern")

	# Leaf-form defaults must not re-arm flowering.
	fern._apply_default_growth_strategy()
	t.check(not fern.uses_flowering,
		"_apply_default_growth_strategy keeps fern non-flowering")

	# ---- Kill stolon co-path (I10.2 / I41.2) ----------------------------------
	fern.current_height = 8
	fern.health = 1.0
	fern._runner_cooldown = 0.0
	fern._runner_active = false
	fern._tick_runner(1.0)
	t.check(not fern._runner_active,
		"java_fern never arms _runner_active via _tick_runner")
	# Extra ticks must still no-op.
	for _i in 5:
		fern._tick_runner(2.0)
	t.check(not fern._runner_active and fern._runner_handles.is_empty(),
		"fern runner stays inert across repeated ticks")

	var bol: Plant = _make(host, {
		"species_id": "bolbitis",
		"leaf_form": "pinnate",
		"is_epiphyte": true,
		"has_plantlets": false,
		"max_height": 8,
	})
	bol.current_height = 8
	bol.health = 1.0
	bol._runner_cooldown = 0.0
	bol._tick_runner(1.0)
	t.check(not bol._runner_active, "bolbitis never arms substrate runner")

	# Sword plantlets still may use the runner path (control).
	var sword: Plant = _make(host, {
		"species_id": "amazon_sword",
		"leaf_form": "paddle",
		"has_plantlets": true,
		"is_epiphyte": false,
		"max_height": 12,
	})
	t.check(not PlantGenome.is_fern_guild(sword.species_id),
		"amazon_sword is not fern guild")

	# ---- Sori → tip plantlets on old fronds (#649/#650) -----------------------
	# Ensure at least one leaf group exists.
	while fern._leaf_groups.size() < 2 and fern.current_height < fern.max_height:
		fern._grow_one()
	t.check(fern._leaf_groups.size() >= 1,
		"java_fern has leaf groups after growth (%d)" % fern._leaf_groups.size())

	var before_voxels: int = 0
	if not fern._leaf_groups.is_empty():
		before_voxels = (fern._leaf_groups[0] as Array).size()

	# Age fronds past sori + plantlet gates.
	for i in fern._leaf_states.size():
		var st: Dictionary = fern._leaf_states[i]
		st["age_s"] = Plant.FERN_PLANTLET_AGE_S + 1.0

	fern._tick_fern_frond_nursery()
	var sori_count: int = 0
	var plantlet_count: int = 0
	for st2 in fern._leaf_states:
		if bool(st2.get("fern_sori", false)):
			sori_count += 1
		if bool(st2.get("fern_plantlet", false)):
			plantlet_count += 1
	t.check(sori_count >= 1, "old fronds develop sori (got %d)" % sori_count)
	t.check(plantlet_count >= 1,
		"at least one old tip raised a plantlet (got %d)" % plantlet_count)

	if not fern._leaf_groups.is_empty():
		var after_voxels: int = (fern._leaf_groups[0] as Array).size()
		t.check(after_voxels > before_voxels,
			"sori/plantlet voxels appended to old leaf (%d → %d)"
			% [before_voxels, after_voxels])

	var src_idx: int = fern._fern_plantlet_source_leaf_index()
	t.check(src_idx >= 0, "plantlet source leaf index resolved")
	var tip_local: Vector3 = fern._leaf_group_tip_local(src_idx)
	var stem_fallback: Vector3 = Vector3(0.0, fern._get_stem_top() * 0.82, 0.0)
	t.check(tip_local.distance_to(stem_fallback) > 0.01
			or tip_local.length() > 0.05,
		"detach tip is a leaf-tip local, not a bare stem stub")

	# Young leaf must not get sori.
	var young: Plant = _make(host, {
		"species_id": "java_fern",
		"leaf_form": "lobed",
		"is_epiphyte": true,
		"has_plantlets": true,
		"max_height": 8,
		"asymmetry_seed": 3,
	})
	while young._leaf_groups.size() < 1 and young.current_height < young.max_height:
		young._grow_one()
	for i2 in young._leaf_states.size():
		young._leaf_states[i2]["age_s"] = 5.0
	young._tick_fern_frond_nursery()
	var young_sori: int = 0
	for st3 in young._leaf_states:
		if bool(st3.get("fern_sori", false)):
			young_sori += 1
	t.check(young_sori == 0, "young fronds have zero sori")

	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(3, params)
	return p
