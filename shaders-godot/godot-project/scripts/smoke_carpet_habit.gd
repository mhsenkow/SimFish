extends SceneTree

# PA-B07 — carpet CO₂→habit scalar, creeping MC/HC builder, stolon node roots.
# Keeps VISUAL_TRUTH #273 peer lattice API intact.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_carpet_habit")
	var host := Node3D.new()
	host.name = "CarpetHabitHost"
	root.add_child(host)

	# ---- CO₂ → habit curves (MC shallow, HC/glosso steep) --------------------
	var mc: Plant = _make(host, {
		"species_id": "monte_carlo",
		"leaf_form": "round",
		"is_carpet": true,
		"co2_demand": 0.45,
		"max_height": 2,
		"leaf_size_mult": 0.32,
		"asymmetry_seed": 11,
	})
	var hc: Plant = _make(host, {
		"species_id": "hc_cuba",
		"leaf_form": "round",
		"is_carpet": true,
		"co2_demand": 0.95,
		"max_height": 2,
		"leaf_size_mult": 0.2,
		"asymmetry_seed": 22,
	})
	var gl: Plant = _make(host, {
		"species_id": "glossostigma",
		"leaf_form": "spade",
		"is_carpet": true,
		"co2_demand": 0.8,
		"max_height": 2,
		"leaf_size_mult": 0.36,
		"asymmetry_seed": 33,
	})

	t.check(mc._carpet_creep_species() and hc._carpet_creep_species()
			and gl._carpet_creep_species(),
		"MC / HC / glosso are carpet_creep guild")
	t.check(mc._carpet_round_creep_species() and hc._carpet_round_creep_species()
			and not gl._carpet_round_creep_species(),
		"only MC/HC use round creeping builder")

	var mc_lo: float = mc._carpet_habit_from_met(0.15)
	var mc_hi: float = mc._carpet_habit_from_met(0.95)
	var hc_lo: float = hc._carpet_habit_from_met(0.15)
	var hc_hi: float = hc._carpet_habit_from_met(0.95)
	var gl_lo: float = gl._carpet_habit_from_met(0.15)
	var gl_hi: float = gl._carpet_habit_from_met(0.95)
	t.check(mc_hi > mc_lo + 0.15, "MC habit rises with CO₂ (%.2f→%.2f)" % [mc_lo, mc_hi])
	t.check(hc_hi > hc_lo + 0.35, "HC habit rises steeply (%.2f→%.2f)" % [hc_lo, hc_hi])
	t.check(gl_hi > gl_lo + 0.30, "glosso habit rises steeply (%.2f→%.2f)" % [gl_lo, gl_hi])
	t.check(mc_lo > hc_lo + 0.15,
		"MC stays more compact at low CO₂ than HC (%.2f vs %.2f)" % [mc_lo, hc_lo])
	t.check((hc_hi - hc_lo) > (mc_hi - mc_lo),
		"HC CO₂ form delta exceeds MC (%.2f vs %.2f)"
			% [hc_hi - hc_lo, mc_hi - mc_lo])

	# ---- Creeping builder + node roots under high CO₂ -----------------------
	mc._co2_upright = 0.95
	hc._co2_upright = 0.95
	gl._co2_upright = 0.95
	var mc_roots_before: int = mc.root_voxels.size()
	var hc_roots_before: int = hc.root_voxels.size()
	var gl_roots_before: int = gl.root_voxels.size()
	mc._grow_one()
	hc._grow_one()
	gl._grow_one()
	t.check(not mc._leaf_groups.is_empty(), "MC creeping builder emitted leaves")
	t.check(not hc._leaf_groups.is_empty(), "HC creeping builder emitted leaves")
	t.check(not gl._leaf_groups.is_empty(), "glosso habit path emitted leaves")
	t.check(mc.root_voxels.size() > mc_roots_before,
		"MC node roots on creeping touchdown")
	t.check(hc.root_voxels.size() > hc_roots_before,
		"HC node roots on creeping touchdown")
	t.check(gl.root_voxels.size() > gl_roots_before,
		"glosso node roots on creeping touchdown")

	# High habit keeps pads near the substrate (mat, not column).
	var mc_hi_y: float = _mean_leaf_y(mc)
	for group in mc._leaf_groups:
		t.equals(group.size(), 5, "radius-one pad retains all four edges")
		for handle in group:
			t.check(handle.transform.basis.y.normalized().dot(Vector3.UP) > 0.97,
				"CO₂-rich carpet pads rest nearly flat")
	var mc_leggy := _make(host, {
		"species_id": "monte_carlo",
		"leaf_form": "round",
		"is_carpet": true,
		"co2_demand": 0.45,
		"max_height": 2,
		"leaf_size_mult": 0.32,
		"asymmetry_seed": 11,
	})
	mc_leggy._co2_upright = 0.05
	mc_leggy._grow_one()
	var mc_lo_y: float = _mean_leaf_y(mc_leggy)
	t.check(mc_lo_y > mc_hi_y + 0.01,
		"unmet CO₂ raises carpet leaf height (lo=%.3f hi=%.3f)" % [mc_lo_y, mc_hi_y])

	# ---- Runner touchdown roots + #273 lattice API preserved ----------------
	var runner_roots_before: int = mc.root_voxels.size()
	mc._runner_origin = Vector3.ZERO
	mc._runner_target = Vector3(1.6, 0.0, 0.0)
	mc._runner_active = true
	mc._runner_progress = 0.0
	mc._runner_handles.clear()
	mc._runner_segment_descs.clear()
	mc._runner_tip_descs.clear()
	mc._prepare_runner_descriptors(false)
	mc._advance_runner(mc.RUNNER_SEGMENT_TIME * 2.5)
	t.check(mc.root_voxels.size() > runner_roots_before,
		"carpet runner segments grow node-root nubs")
	t.check(mc._carpet_stolon_runner_species(),
		"VT #273 runner-species gate still true for MC")
	t.check(mc.has_method("_refresh_carpet_stolon_links"),
		"VT #273 peer lattice refresh still present")
	# #289 stem path stays banned for carpets.
	t.check(not mc._stem_node_roots_apply(0.2),
		"stem #289 nubs stay off carpets (stolon path only)")

	var hair: Plant = _make(host, {
		"species_id": "dwarf_hairgrass",
		"leaf_form": "needle",
		"is_carpet": true,
		"co2_demand": 0.4,
	})
	t.check(not hair._carpet_creep_species(),
		"hairgrass stays out of creeping MC/HC/glosso guild")

	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	# initial_height 0 — grow explicitly under controlled CO₂ habit.
	p.init(0, params)
	return p


func _mean_leaf_y(p: Plant) -> float:
	var sum: float = 0.0
	var n: int = 0
	for grp in p._leaf_groups:
		if not (grp is Array):
			continue
		for h in grp:
			if h is VoxelBatch.Handle:
				sum += (h as VoxelBatch.Handle).transform.origin.y
				n += 1
			elif h is Node3D:
				sum += (h as Node3D).position.y
				n += 1
	if n == 0:
		return 0.0
	return sum / float(n)
