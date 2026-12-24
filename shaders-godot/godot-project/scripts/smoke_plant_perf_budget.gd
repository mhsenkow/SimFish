extends SceneTree

# PA-E04 / A47 I47.a–b / NATURALISM #633 (+ #640 tick-budget clause).
# Honesty gate for plant-sim ceilings at 96 / 200 / 500 plants.
# Ledger: docs/MOTION_BUDGET.md — Plants section.
#
# Measures the distance-bucketed plant slice only (not full World render).
# CI ceilings are ~2× the reference Mac targets, times how much slower than that
# Mac this machine runs a fixed script loop. A hosted runner is about 3× slower,
# which read as a regression; a real one still fails on either machine.

const PlantScript := preload("res://scripts/plant.gd")
const PlantTickStub := preload("res://scripts/plant_tick_test_stub.gd")

# Reference targets (MOTION_BUDGET) → CI ceilings (~2×).
const CEILING_MS_96: float = 8.0
const CEILING_MS_200: float = 12.0
const CEILING_MS_500: float = 16.0
const SPIKE_MS_500: float = 24.0

# _machine_us() on the reference Mac.
const REFERENCE_US: float = 6850.0
const MAX_SLOWDOWN: float = 4.0

const WARMUP_TICKS: int = 6
const SAMPLE_TICKS: int = 12


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_perf_budget")

	# ---- Ledger ↔ code contracts ---------------------------------------------
	t.equals(SimDriver.CROWD_HALF_TICK_PLANTS, 96,
		"crowd half-tick threshold matches MOTION_BUDGET")
	t.equals(PlantSkeleton.SIDE_SHOOT_CAP, 6,
		"skeleton SIDE_SHOOT_CAP stays shared (not multiplied)")
	t.equals(Plant.RUNNER_VOXEL_COUNT, 6,
		"runner segment cap matches ledger")
	t.check(is_equal_approx(SimDriver.PLANT_TICK_NEAR_DIST_SQ, 32.0 * 32.0),
		"near plant bucket ≤32 u")
	t.check(is_equal_approx(SimDriver.PLANT_TICK_FAR_DIST_SQ, 44.0 * 44.0),
		"far plant bucket starts past 44 u")

	# Divisor behaviour: calm near → crowd_min; calm far → 4; stressed → crowd_min.
	var host := Node3D.new()
	root.add_child(host)
	var sim := SimDriver.new()
	host.add_child(sim)
	# Do not let SimDriver's _physics_process run a full World tick in this
	# headless harness — we only call the plant-slice helpers directly.
	sim.set_physics_process(false)
	sim.set_process(false)
	var camera := Camera3D.new()
	host.add_child(camera)
	camera.global_position = Vector3.ZERO
	var probe: Plant = PlantTickStub.new()
	host.add_child(probe)
	probe.global_position = Vector3(10.0, 0.0, 0.0)
	probe.health = 1.0
	sim.plants.clear()
	sim.plants.append(probe)
	t.equals(sim._plant_tick_divisor(probe, camera), 1,
		"≤96 plants: calm near ticks at 1×")
	probe.global_position = Vector3(60.0, 0.0, 0.0)
	t.equals(sim._plant_tick_divisor(probe, camera), 4,
		"calm far plant uses 4× bucket")
	probe.health = 0.5
	t.equals(sim._plant_tick_divisor(probe, camera), 1,
		"stressed far plant stays on crowd_min (1 when uncrowded)")
	probe.free()
	sim.plants.clear()

	# Crowd divisor engages once the meadow crosses the soft threshold.
	var crowd_probe: Plant = PlantTickStub.new()
	host.add_child(crowd_probe)
	crowd_probe.global_position = Vector3(5.0, 0.0, 0.0)
	crowd_probe.health = 1.0
	for _i in 97:
		sim.plants.append(crowd_probe)
	t.equals(sim._plant_tick_divisor(crowd_probe, camera), 2,
		">96 plants: calm near uses crowd_min 2×")
	sim.plants.clear()
	crowd_probe.free()

	# ---- Timed plant-slice honesty -------------------------------------------
	var slow: float = clampf(_machine_us() / REFERENCE_US, 1.0, MAX_SLOWDOWN)
	var ms96: Dictionary = _measure_plant_slice(host, sim, camera, 96)
	var ms200: Dictionary = _measure_plant_slice(host, sim, camera, 200)
	var ms500: Dictionary = _measure_plant_slice(host, sim, camera, 500)

	slow = clampf(maxf(slow, _machine_us() / REFERENCE_US), 1.0, MAX_SLOWDOWN)
	print("[smoke_plant_perf_budget] this machine is %.2f× the reference time" % slow)

	t.check(float(ms96["median"]) <= CEILING_MS_96 * slow,
		"96-plant plant-sim ≤ %.1f ms (got %.2f)" % [
			CEILING_MS_96 * slow, float(ms96["median"])])
	t.check(float(ms200["median"]) <= CEILING_MS_200 * slow,
		"200-plant plant-sim ≤ %.1f ms (got %.2f)" % [
			CEILING_MS_200 * slow, float(ms200["median"])])
	t.check(float(ms500["median"]) <= CEILING_MS_500 * slow,
		"500-plant plant-sim ≤ %.1f ms (got %.2f)" % [
			CEILING_MS_500 * slow, float(ms500["median"])])
	t.check(float(ms500["spike"]) <= SPIKE_MS_500 * slow,
		"500-plant plant-sim spike ≤ %.1f ms (got %.2f)" % [
			SPIKE_MS_500 * slow, float(ms500["spike"])])

	host.queue_free()
	await process_frame
	if t.failures.is_empty():
		print("[smoke_plant_perf_budget] OK — 96=%.2f ms, 200=%.2f ms, 500=%.2f ms (spike %.2f)" % [
			float(ms96["median"]), float(ms200["median"]),
			float(ms500["median"]), float(ms500["spike"])])
	quit(t.finish())


# Best of seven runs of a fixed mix of what a plant tick does: float maths,
# array and dictionary access, and calls. The best run is the least disturbed.
func _machine_us() -> float:
	var best: float = INF
	var cells: Array[float] = []
	cells.resize(64)
	cells.fill(0.5)
	var state: Dictionary = {"health": 0.7, "light": 0.4}
	for _run in 7:
		var t0: int = Time.get_ticks_usec()
		for i in 40000:
			var k: int = i & 63
			cells[k] = lerpf(cells[k], sin(float(i) * 0.01), 0.1)
			state["health"] = clampf(float(state["health"]) + cells[k] * 0.001, 0.0, 1.0)
		best = minf(best, float(Time.get_ticks_usec() - t0))
	return best


func _measure_plant_slice(host: Node3D, sim: SimDriver, camera: Camera3D,
		n: int) -> Dictionary:
	seed(0x633A00 + n)
	var substrate := SubstrateGrid.new()
	substrate.init(24.0, 14.0, 1.0)
	host.add_child(substrate)
	sim.substrate = substrate
	sim.plants.clear()
	sim._plant_tick_accum.clear()
	sim._plant_tick_index = 0

	var fixtures: Array[Plant] = []
	# Real Plants carry biology + sleep; light voxel build keeps construction
	# affordable while still exercising tick_sleep_aware on the honesty path.
	for i in n:
		var plant: Plant = PlantScript.new()
		host.add_child(plant)
		plant.init(1, {
			"leaf_form": "column",
			"max_height": 2,
			"uses_flowering": false,
			"asymmetry_seed": 1000 + i,
		})
		plant.life_phase = Plant.LifePhase.VEGETATIVE
		plant.health = 1.0
		plant._health_smooth = 1.0
		# Spread across near / mid / far buckets relative to camera at origin.
		var ring: float = 8.0 + float(i % 7) * 8.0
		var ang: float = float(i) * 0.37
		plant.global_position = Vector3(cos(ang) * ring, 0.2, sin(ang) * ring)
		sim.register_plant(plant)
		fixtures.append(plant)

	for _w in WARMUP_TICKS:
		_tick_plant_slice(sim, camera)

	var samples: Array[float] = []
	for _s in SAMPLE_TICKS:
		var t0: int = Time.get_ticks_usec()
		_tick_plant_slice(sim, camera)
		samples.append(float(Time.get_ticks_usec() - t0) / 1000.0)

	for plant in fixtures:
		plant.free()
	sim.plants.clear()
	sim._plant_tick_accum.clear()
	sim.substrate = null
	substrate.free()

	samples.sort()
	return {
		"median": samples[samples.size() >> 1],
		"spike": samples[samples.size() - 1],
	}


func _tick_plant_slice(sim: SimDriver, camera: Camera3D) -> void:
	sim._plant_tick_index += 1
	for p in sim.plants:
		if is_instance_valid(p):
			sim._tick_plant_distance_bucketed(p, SimDriver.SIM_DT, camera)
