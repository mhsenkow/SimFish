extends SceneTree

# PA-C06 / NATURALISM #5/#18 — wire ls_angle / ls_depth / branch_prob into
# axillary + BranchPlant placement. Default branch_prob=0 stays zero-effect.

const PlantScript := preload("res://scripts/plant.gd")
const BranchScript := preload("res://scripts/branch_plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_ls_wire")
	var host := Node3D.new()
	host.name = "LsWireHost"
	root.add_child(host)

	_check_takeoff_from_ls_angle(t, host)
	_check_second_order_chance(t, host)
	_check_axillary_uses_angle(t, host)
	_check_branch_plant_jitter_and_depth(t, host)

	host.queue_free()
	await process_frame
	print("SMOKE_PLANT_LS_WIRE_OK")
	quit(t.finish())


func _make_stem(host: Node3D, overrides: Dictionary = {}) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	var cfg: Dictionary = {
		"leaf_form": "lance",
		"whorled_leaves": true,
		"whorl_count": 3,
		"phyllotaxis": "whorled",
		"max_height": 24,
		"growth_rate": 0.25,
		"asymmetry_seed": 4242,
		"ls_angle": 35.0,
		"ls_depth": 2,
		"branch_prob": 0.0,
		"auxin_dominance": 0.6,
	}
	for k in overrides.keys():
		cfg[k] = overrides[k]
	p.water_surface_y = 50.0
	p.init(10, cfg)
	return p


func _check_takeoff_from_ls_angle(t: TestSupport.Suite, host: Node3D) -> void:
	var a: Plant = _make_stem(host, {"ls_angle": 40.0, "asymmetry_seed": 11})
	var b: Plant = _make_stem(host, {"ls_angle": 40.0, "asymmetry_seed": 99})
	var deg_a: float = a._branch_takeoff_deg(5)
	var deg_b: float = b._branch_takeoff_deg(5)
	t.in_range(deg_a, 40.0 * 0.85, 40.0 * 1.15, "takeoff stays within ±15% of ls_angle")
	t.in_range(deg_b, 40.0 * 0.85, 40.0 * 1.15, "second seed also within ±15%")
	t.check(not is_equal_approx(deg_a, deg_b),
		"asymmetry_seed changes takeoff jitter (%.2f vs %.2f)" % [deg_a, deg_b])

	var steep: Plant = _make_stem(host, {"ls_angle": 20.0, "asymmetry_seed": 11})
	t.check(steep._branch_takeoff_deg(5) < a._branch_takeoff_deg(5),
		"lower ls_angle → shallower takeoff")
	a.queue_free()
	b.queue_free()
	steep.queue_free()


func _check_second_order_chance(t: TestSupport.Suite, host: Node3D) -> void:
	var plain: Plant = _make_stem(host, {"branch_prob": 0.0, "ls_depth": 3})
	t.approx(plain._second_order_branch_chance(1), 0.0,
		"branch_prob 0 → no second-order chance")

	var bushy: Plant = _make_stem(host, {"branch_prob": 0.8, "ls_depth": 3})
	var d1: float = bushy._second_order_branch_chance(1)
	var d2: float = bushy._second_order_branch_chance(2)
	t.check(d1 > 0.0, "opted-in branch_prob unlocks depth-1 forks")
	t.check(d2 > 0.0 and d2 < d1, "chance decays with depth (%.3f → %.3f)" % [d1, d2])
	t.approx(bushy._second_order_branch_chance(3), 0.0,
		"depth >= ls_depth blocks further forks")

	var shallow: Plant = _make_stem(host, {"branch_prob": 0.8, "ls_depth": 1})
	t.approx(shallow._second_order_branch_chance(1), 0.0,
		"ls_depth 1 forbids second-order")
	plain.queue_free()
	bushy.queue_free()
	shallow.queue_free()


func _check_axillary_uses_angle(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make_stem(host, {
		"ls_angle": 45.0,
		"ls_depth": 2,
		"branch_prob": 0.0,
		"asymmetry_seed": 77,
	})
	t.check(p.uses_stem_skeleton(), "stem path uses skeleton axillary")
	p.trim_for_aquascape(0.35, "top")
	t.check(p._pending_axillary.size() >= 1, "trim queues axillary")
	var aux_before: int = p._aux_handles.size()
	var grew: bool = p._grow_one()
	t.check(grew, "axillary growth tick runs")
	t.check(p._aux_handles.size() > aux_before,
		"axillary shoot places stem voxels under ls_angle")
	# With branch_prob=0, second-order must not explode the handle count.
	var after_primary: int = p._aux_handles.size()
	p.branch_prob = 0.0
	p.ls_depth = 3
	if not p._pending_axillary.is_empty():
		var bud: int = p._pending_axillary.pop_front()
		if bud < p.skeleton.node_count():
			p._grow_axillary_shoot(
				p.ramp_override if p.ramp_override.size() == 6 else Plant.PLANT_RAMP,
				bud, 0)
	t.check(p._aux_handles.size() - after_primary < 12,
		"branch_prob 0 keeps axillary non-recursive")
	p.queue_free()


func _check_branch_plant_jitter_and_depth(t: TestSupport.Suite, host: Node3D) -> void:
	var bp: BranchPlant = BranchScript.new()
	host.add_child(bp)
	bp.init(0, {
		"max_height": 12,
		"ls_angle": 42.0,
		"ls_depth": 2,
		"ls_ratio": 0.5,
		"branch_prob": 0.6,
		"asymmetry_seed": 333,
	})
	t.approx(bp.branch_angle_deg, 42.0, "BranchPlant.init maps ls_angle")
	t.equals(bp.max_branch_depth, 2, "BranchPlant.init maps ls_depth")
	var ang0: float = bp._branch_angle_jittered(0)
	var ang1: float = bp._branch_angle_jittered(1)
	t.in_range(ang0, 42.0 * 0.85, 42.0 * 1.15, "spawn angle within ±15%")
	t.check(not is_equal_approx(ang0, ang1), "jitter key diversifies angles")

	var chance_plain: float = bp.branch_chance
	bp.branch_prob = 0.0
	t.approx(bp._effective_branch_chance(), chance_plain,
		"branch_prob 0 leaves BranchPlant chance unchanged")
	bp.branch_prob = 1.0
	t.check(bp._effective_branch_chance() > chance_plain,
		"high branch_prob raises effective fork chance")

	# Force a first-order spawn and confirm child inherits depth + decaying genes.
	bp.branch_prob = 0.8
	bp.branch_chance = 1.0
	bp.branch_interval = 1
	bp.current_height = 4
	bp._last_branch_at = -99
	bp.branch_depth = 0
	bp.max_branch_depth = 2
	bp._spawn_branch()
	t.equals(bp._branches.size(), 1, "spawn creates one child")
	var child: BranchPlant = bp._branches[0]
	t.equals(child.branch_depth, 1, "child depth increments")
	t.check(child.branch_chance < bp.branch_chance,
		"child fork chance decays")
	t.check(child.branch_prob < 0.8 and child.branch_prob > 0.0,
		"child branch_prob decays but stays opted-in")
	t.approx(child.ls_angle, 42.0, "child inherits ls_angle")
	t.equals(child.max_branch_depth, 2, "child keeps ls_depth cap")
	bp.queue_free()
