class_name PlantEcology
extends RefCounted

# Shared ecological queries and response curves across the 6 plant scripts
# (plant.gd, floating_plant.gd, spiral_plant.gd, coral.gd, moss_ball.gd,
# plant_fragment.gd) — Item 36.


static func warmth_at(world: Object, pos: Vector3, fallback: float = 0.5) -> float:
	return SimGate.effective_warmth_at(world, pos, fallback)


static func temp_response(warmth: float, temp_opt: float,
		floor_val: float = 0.35, ceil_val: float = 1.15) -> float:
	return clampf(1.0 - absf(warmth - temp_opt) * 1.4, floor_val, ceil_val)


static func flow_at(world: Object, pos: Vector3) -> Vector3:
	return SimGate.sample_flow(world, pos)


static func daylight_factor(sim: Object, fallback: float = 1.0) -> float:
	return clampf(SimGate.daylight(sim, fallback), 0.0, 1.0)


static func irradiance_at(world: Object, sim: Object, pos: Vector3,
		fallback: float = 0.5) -> float:
	if world != null and is_instance_valid(world):
		return clampf(SimGate.irradiance_at(world, pos, fallback), 0.0, 2.0)
	if sim != null and is_instance_valid(sim):
		return clampf(SimGate.irradiance(sim, fallback), 0.0, 2.0)
	return fallback


static func nitrate_factor(sim: Object, half_sat: float = 0.35) -> float:
	if sim == null or not is_instance_valid(sim):
		return 0.5
	var wc: Variant = sim.get("water_chemistry")
	if wc == null or not is_instance_valid(wc):
		return 0.5
	var no3: float = maxf(0.0, float(wc.get("nitrate")))
	return clampf(no3 / (no3 + maxf(half_sat, 0.01)), 0.0, 1.0)
