extends SceneTree

# PERFORMANCE_UNTHROTTLED #100 — automated 150-fish contract receipt (headless).

const _MindTickScript = preload("res://scripts/mind_tick.gd")


func _initialize() -> void:
	await process_frame
	var failed: Array[String] = []
	var ms50: float = _measure_sim_tick_ms(root, 50)
	var ms150: float = _measure_sim_tick_ms(root, 150)
	TestSupport.check(failed, ms150 <= ms50 * 4.5,
		"150-fish tick within 4.5× 50-fish baseline (%.1f vs %.1f ms)" % [ms150, ms50])
	TestSupport.check(failed, ms150 <= 490.0,
		"150-fish tick under CI ceiling (%.1f ms)" % ms150)
	PerfGovernor.record_ledger(100, int(ms150 * 1000.0), int(ms50 * 1000.0))
	var hz: float = _MindTickScript.achieved_hz_per_fish()
	TestSupport.check(failed, hz >= 0.0, "mind Hz stats available")
	# NB: quit() does NOT return in Godot — the tree is asked to quit and
	# execution continues. This used to be `quit(0)` on success followed by a
	# bare `quit(1)`, so the success path fell straight through and the smoke
	# exited 1 even when it passed: it could never go green. Routing the code
	# through TestSupport.report() makes a single exit the only shape
	# available (BROAD_DIRECTIONS #10/#11).
	if failed.is_empty():
		print("[smoke] perf_contract OK (150-fish %.1f ms, 50-fish %.1f ms, %.1f Hz/fish)" % [
			ms150, ms50, hz])
	quit(TestSupport.report("smoke_perf_contract", failed))


static func _measure_sim_tick_ms(tree_root: Node, n_fish: int) -> float:
	# Median of independent fixtures reduces shared-runner scheduling noise.
	# Each sample still averages the same eight real simulation ticks.
	var runs: Array[float] = []
	for _repeat in 3:
		runs.append(_measure_sim_tick_ms_once(tree_root, n_fish))
	runs.sort()
	return runs[1]


static func _measure_sim_tick_ms_once(tree_root: Node, n_fish: int) -> float:
	var cfg: Node = tree_root.get_node_or_null("/root/TankConfig")
	var prev_brain: Variant = null
	if cfg != null and cfg.get("mind_brain_threads") != null:
		prev_brain = cfg.mind_brain_threads
		cfg.mind_brain_threads = false
	# Each population starts from the same reproducible random stream.
	seed(0xF15C)
	var fixtures: Array[Fish] = []
	var sim: SimDriver = SimDriver.new()
	tree_root.add_child(sim)
	for i in n_fish:
		var fish: Fish = Fish.new()
		tree_root.add_child(fish)
		fish.id = "contract_%d_%d" % [n_fish, i]
		fish.position = Vector3(
			randf_range(-6.0, 6.0), randf_range(2.0, 6.0), randf_range(-3.0, 3.0))
		fish.maturity = Fish.MATURITY_ADULT
		sim.register_fish(fish)
		fixtures.append(fish)
	for _w in 12:
		sim._tick(SimDriver.SIM_DT)
	var total_usec: int = 0
	const SAMPLES: int = 8
	for _s in SAMPLES:
		var t0: int = Time.get_ticks_usec()
		sim._tick(SimDriver.SIM_DT)
		total_usec += Time.get_ticks_usec() - t0
	# queue_free never runs between these two synchronous measurements.
	# Dispose the 50-fish fixture before constructing the 150-fish fixture.
	for fish in fixtures:
		fish.free()
	sim.free()
	if prev_brain != null and cfg != null:
		cfg.mind_brain_threads = prev_brain
	return float(total_usec) / float(SAMPLES) / 1000.0
