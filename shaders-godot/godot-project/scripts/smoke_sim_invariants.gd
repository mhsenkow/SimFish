extends SceneTree

# QA-042 — Seeded property-based simulation invariants gate.
# Runs multiple seeded tank setups through SimDriver ticks and asserts universal
# invariants: non-negative finite chemistry, bounded O2/stability, finite creature
# positions inside generous physical bounds, and bounded entity counts.


func _check_seed(t: TestSupport.Suite, seed_val: int) -> void:
	seed(seed_val)
	var sim := SimDriver.new()
	var sub := SubstrateGrid.new()
	sub.init(4.0, 2.0, 1.0)
	sim.substrate = sub
	root.add_child(sim)
	var fishes: Array[Fish] = []
	var plants: Array[Plant] = []

	for i in 8:
		var f := Fish.new()
		root.add_child(f)
		f.id = "inv-fish-%d-%d" % [seed_val, i]
		f.species = "guppy" if i % 2 == 0 else "neon_tetra"
		f.maturity = Fish.MATURITY_ADULT
		f.position = Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 5.5), randf_range(-1.5, 1.5))
		sim.register_fish(f)
		fishes.append(f)

	for i in 4:
		var p := Plant.new()
		root.add_child(p)
		p.position = Vector3(randf_range(-3.5, 3.5), 1.0, randf_range(-1.5, 1.5))
		sim.register_plant(p)
		plants.append(p)

	sim.spawn_player_food(Vector3(0.0, 6.0, 0.0))

	for step in 90:
		sim._tick(SimDriver.SIM_DT)
		if step == 29 or step == 59 or step == 89:
			var chem: WaterChemistry = sim.water_chemistry
			t.check(is_finite(chem.ammonia) and chem.ammonia >= 0.0,
				"seed 0x%X step %d: ammonia finite & >= 0 (%.4f)" % [seed_val, step, chem.ammonia])
			t.check(is_finite(chem.nitrite) and chem.nitrite >= 0.0,
				"seed 0x%X step %d: nitrite finite & >= 0 (%.4f)" % [seed_val, step, chem.nitrite])
			t.check(is_finite(chem.nitrate) and chem.nitrate >= 0.0,
				"seed 0x%X step %d: nitrate finite & >= 0 (%.4f)" % [seed_val, step, chem.nitrate])
			t.in_range(float(sim.dissolved_o2), 0.0, 1.5,
				"seed 0x%X step %d: dissolved_o2 bounded" % [seed_val, step])
			t.in_range(float(sim.stability), 0.0, 1.5,
				"seed 0x%X step %d: stability bounded" % [seed_val, step])
			t.check(sim.fish.size() <= SaveRepair.MAX_FISH,
				"seed 0x%X step %d: fish count bounded (%d)" % [seed_val, step, sim.fish.size()])

	var all_finite: bool = true
	var max_radius: float = 0.0
	for f in fishes:
		if not is_instance_valid(f):
			continue
		if not f.position.is_finite():
			all_finite = false
		else:
			max_radius = maxf(max_radius, f.position.length())
	t.check(all_finite, "seed 0x%X: all fish positions remain finite" % seed_val)
	t.check(max_radius < 100.0, "seed 0x%X: fish stay within physical tank envelope (max_r=%.2f)" % [seed_val, max_radius])

	for f in fishes:
		if is_instance_valid(f):
			f.queue_free()
	for p in plants:
		if is_instance_valid(p):
			p.queue_free()
	sim.queue_free()


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_sim_invariants")

	for s in [0x1111, 0x2222, 0x3333]:
		_check_seed(t, s)
		await process_frame

	quit(t.finish())
