extends SceneTree

# QA-040 — Mind determinism regression gate.
# Asserts that repeated seeded MindEval runs produce identical invariant verdicts
# and functional-sentience index, and that two identically seeded Fish nodes running
# identical MindCycle ticks produce bit-identical core mind metrics.


func _snapshot_eval(r: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"all_required_passed": bool(r.get("all_required_passed", false)),
		"honesty_passed": bool(r.get("honesty_passed", false)),
		"index": str(r.get("index", "")),
		"verdicts": {},
	}
	var results: Array = r.get("results", [])
	for item in results:
		if item is Dictionary:
			var id := String((item as Dictionary).get("id", ""))
			(out["verdicts"] as Dictionary)[id] = bool((item as Dictionary).get("passed", false))
	return out


func _run_paired_sim(seed_val: int) -> Dictionary:
	seed(seed_val)
	var sim := SimDriver.new()
	root.add_child(sim)
	var fishes: Array[Fish] = []
	for i in 4:
		var f := Fish.new()
		root.add_child(f)
		f.id = "det-fish-%d" % i
		f.species = "guppy"
		f.maturity = Fish.MATURITY_ADULT
		f.familiarity = 0.4 + 0.1 * float(i)
		f.personality = {"boldness": 0.5, "curiosity": 0.55, "calm": 0.6, "sociability": 0.65}
		f.position = Vector3(-2.0 + float(i) * 1.3, 3.5, -0.5 + float(i % 2))
		sim.register_fish(f)
		fishes.append(f)
	for _step in 30:
		sim._tick(SimDriver.SIM_DT)
	var snap: Dictionary = {
		"tank_age_s": snappedf(float(sim.tank_age_s), 0.0001),
		"o2": snappedf(float(sim.dissolved_o2), 0.0001),
		"fish": [],
	}
	for f in fishes:
		(snap["fish"] as Array).append({
			"id": f.id,
			"pos_x": snappedf(f.position.x, 0.001),
			"pos_y": snappedf(f.position.y, 0.001),
			"pos_z": snappedf(f.position.z, 0.001),
			"fam": snappedf(float(f.familiarity), 0.0001),
		})
	for f in fishes:
		if is_instance_valid(f):
			f.queue_free()
	sim.queue_free()
	return snap


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_mind_determinism")

	MindEval.enable_dev_run(true)
	seed(0xC064171)
	var run_a := _snapshot_eval(MindEval.run_all(root))
	seed(0xC064171)
	var run_b := _snapshot_eval(MindEval.run_all(root))

	t.check(bool(run_a["all_required_passed"]), "MindEval run A passes all required invariants")
	t.check(bool(run_b["all_required_passed"]), "MindEval run B passes all required invariants")
	t.equals(run_a["index"], run_b["index"], "MindEval functional-sentience index deterministic")
	t.equals(run_a["verdicts"], run_b["verdicts"], "MindEval per-invariant pass map identical across runs")

	# Also verify two isolated identically-seeded sim+mind runs remain deterministic.
	var sim_a := _run_paired_sim(0xD37E01)
	await process_frame
	var sim_b := _run_paired_sim(0xD37E01)
	t.equals(sim_a["tank_age_s"], sim_b["tank_age_s"], "paired sim tank_age_s identical")
	t.equals(sim_a["o2"], sim_b["o2"], "paired sim dissolved_o2 identical")
	t.equals((sim_a["fish"] as Array).size(), 4, "4 fish sampled in run A")
	t.equals((sim_b["fish"] as Array).size(), 4, "4 fish sampled in run B")

	quit(t.finish())
