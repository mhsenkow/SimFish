extends SceneTree

# PA-B01 — stem tip policy (Plant + PlantSkeleton; not BranchPlant).
#   * Intact apex + auxin_dominance opts in → near-tip buds stay dormant
#     (auxin_at_node gate).
#   * Trim collapses auxin and queues axillary shoots that grow.
#   * sympodial=true hands leadership to a sub-apical renewal bud each
#     internode (handoff count > 0); monopodial stays quiet.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_stem_tip")
	var host := Node3D.new()
	host.name = "StemTipHost"
	root.add_child(host)

	_check_not_branch_plant(t, host)
	_check_auxin_suppresses_near_tip(t, host)
	_check_trim_releases_axillary(t, host)
	_check_sympodial_handoff(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _make(host: Node3D, params: Dictionary, height: int = 1) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	var merged: Dictionary = {
		"leaf_form": "lance",
		"max_height": 40,
		"asymmetry_seed": 77,
		"sway_amplitude": 0.12,
		"whorled_leaves": true,
		"phyllotaxis": "whorled",
		"whorl_count": 3,
	}
	merged.merge(params, true)
	p.water_surface_y = 50.0
	p.init(height, merged)
	return p


func _check_not_branch_plant(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {"auxin_dominance": 0.7}, 8)
	t.check(p.uses_stem_skeleton(), "Rotala-class stem uses PlantSkeleton")
	t.check(not (p is BranchPlant), "stem tip policy stays off BranchPlant")
	p.free()


func _check_auxin_suppresses_near_tip(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {"auxin_dominance": 0.9, "sympodial": false}, 12)
	t.check(p.auxin_at_node(p.current_height - 1) > p.auxin_at_node(1),
		"auxin decays from apex toward base")
	t.check(p._auxin_suppresses_lateral(p.current_height - 1),
		"near-tip node is auxin-suppressed under strong dominance")
	t.check(not p._auxin_suppresses_lateral(1),
		"basal node is below the auxin gate")
	# Rich nutrients + unlucky roll still cannot pick a tip-adjacent bud
	# while the polar gate is hot.
	p._growth_diag["nutrient_mult"] = 1.0
	var tip_zone: int = -1
	for _i in 24:
		var bud: int = p.skeleton.pick_released_bud(
			p.auxin_dominance, 1.0, 0.0, 0.0, p._auxin_by_node, p._lateral_auxin_gate())
		if bud >= 0:
			tip_zone = bud
			break
	t.check(tip_zone < 0 or tip_zone <= p.skeleton.last_vertical_index() - 3,
		"auxin gate keeps release outside the tip dormancy band (got %d)" % tip_zone)
	p.free()


func _check_trim_releases_axillary(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {"auxin_dominance": 0.85, "sympodial": false}, 14)
	var nodes_before: int = p.skeleton.node_count()
	p.trim_for_aquascape(0.4, "top")
	t.check(p.skeleton.node_count() < nodes_before, "trim shortens the stem")
	t.check(not p.skeleton.apex_present, "trim removes the apex")
	t.check(p.auxin_at_node(1) == 0.0, "trim zeros polar auxin")
	t.check(p._pending_axillary.size() >= 1, "trim queues axillary buds")
	var aux_before: int = p._aux_handles.size()
	var leaves_before: int = p._leaf_groups.size()
	var grew: bool = p._grow_one()
	t.check(grew, "post-trim growth tick runs")
	t.check(p._aux_handles.size() > aux_before, "axillary shoot adds stem segments")
	t.check(p._leaf_groups.size() > leaves_before, "axillary shoot carries a leaf")
	p.free()


func _check_sympodial_handoff(t: TestSupport.Suite, host: Node3D) -> void:
	var mono: Plant = _make(host, {"auxin_dominance": 0.6, "sympodial": false}, 6)
	var sym: Plant = _make(host, {"auxin_dominance": 0.6, "sympodial": true}, 6)
	t.equals(mono._sympodial_handoff_count, 0, "monopodial starts with zero handoffs")
	# Grow several internodes; sympodial should hand off each cycle.
	for _i in 5:
		mono._grow_one()
		sym._grow_one()
		# Drain a queued axillary so the next internode can run.
		if not mono._pending_axillary.is_empty():
			mono._grow_one()
		if not sym._pending_axillary.is_empty():
			sym._grow_one()
	t.equals(mono._sympodial_handoff_count, 0, "monopodial never hands off the tip")
	t.check(sym._sympodial_handoff_count >= 2,
		"sympodial hands off across internodes (got %d)" % sym._sympodial_handoff_count)
	t.check(sym.skeleton.side_shoot_nodes.size() >= 1,
		"sympodial handoff records side-shoot nodes")
	mono.free()
	sym.free()
