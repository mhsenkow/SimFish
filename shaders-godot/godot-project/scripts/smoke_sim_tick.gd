extends SceneTree

# Headless multi-tick sim with brain pool + felt-self (main + worker threads).


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_sim_tick")
	var sim: SimDriver = SimDriver.new()
	root.add_child(sim)
	var fishes: Array[Fish] = []
	seed(0x51A7)
	for i in 12:
		var f: Fish = Fish.new()
		root.add_child(f)
		f.id = "sim-tick-%d" % i
		f.fish_name = "TickSmoke" if i == 0 else ""
		f.familiarity = 0.3 + float(i) * 0.04
		f.personality = {"boldness": 0.5, "curiosity": 0.5, "calm": 0.5, "sociability": 0.5}
		f.position = Vector3(randf_range(-4.0, 4.0), randf_range(2.0, 5.0), randf_range(-2.0, 2.0))
		f.maturity = Fish.MATURITY_ADULT
		sim.register_fish(f)
		fishes.append(f)
	for _w in 3:
		sim._tick(SimDriver.SIM_DT)
	for step in 80:
		sim._tick(SimDriver.SIM_DT)
		if step % 4 == 0:
			await process_frame
	t.equals(fishes.size(), 12, "12 fish spawned")
	var finite_count: int = 0
	for f in fishes:
		if is_instance_valid(f) and f.position.is_finite():
			finite_count += 1
	t.equals(finite_count, 12, "all 12 fish remain valid with finite positions after 80 ticks")
	t.check(is_finite(float(sim.tank_age_s)) and float(sim.tank_age_s) > 0.0,
		"sim tank_age_s advances cleanly (%.2f)" % float(sim.tank_age_s))
	print("[smoke_sim_tick] OK steps=80 fish=12")
	for f in fishes:
		if is_instance_valid(f):
			f.queue_free()
	sim.queue_free()
	quit(t.finish())
