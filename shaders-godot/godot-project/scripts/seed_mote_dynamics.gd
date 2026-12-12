extends RefCounted

const MAX_LIFETIME_S: float = 8.0
const SETTLE_SPEED: float = 0.42
const SPORE_SETTLE_SPEED: float = 0.22
const MAX_HORIZONTAL_SPEED: float = 0.9
const SPORE_MAX_HORIZONTAL_SPEED: float = 1.15


static func make_state(start: Vector3, genome: Dictionary, dormancy: Dictionary,
		lifetime_s: float = 5.0, surface_only: bool = false,
		quantity: float = 0.35) -> Dictionary:
	return {
		"position": start,
		"velocity": Vector3.ZERO,
		"genome": genome.duplicate(true),
		"dormancy": dormancy.duplicate(true),
		"life": clampf(lifetime_s, 0.5, MAX_LIFETIME_S),
		"surface_only": surface_only,
		"quantity": clampf(quantity, 0.01, 0.35),
		"prefer_hardscape": false,
	}


# PA-D05 / NATURALISM #406 — spore mist: slower sink, stronger flow ride,
# lands for hardscape lodge (never substrate seed-bank).
static func make_spore_state(start: Vector3, genome: Dictionary,
		lifetime_s: float = 6.0, quantity: float = 0.18) -> Dictionary:
	var state: Dictionary = make_state(
		start, genome, {}, lifetime_s, false, quantity)
	state["prefer_hardscape"] = true
	state["spore_mist"] = true
	return state


static func integrate(state: Dictionary, dt: float, flow: Vector3,
		floor_y: float, water_y: float, clamp_xz: Callable) -> bool:
	var step: float = clampf(dt, 0.0, 0.25)
	state.life = maxf(0.0, float(state.get("life", 0.0)) - step)
	var pos: Vector3 = state.get("position", Vector3.ZERO)
	var vel: Vector3 = state.get("velocity", Vector3.ZERO)
	var surface_only: bool = bool(state.get("surface_only", false))
	var spore: bool = bool(state.get("prefer_hardscape", false)) \
			or bool(state.get("spore_mist", false))
	var target_y: float = water_y - 0.04 if surface_only else floor_y
	var h_cap: float = SPORE_MAX_HORIZONTAL_SPEED if spore else MAX_HORIZONTAL_SPEED
	var sink: float = SPORE_SETTLE_SPEED if spore else SETTLE_SPEED
	var horizontal := Vector3(flow.x, 0.0, flow.z).limit_length(h_cap)
	# Spore mist rides flow harder so geography follows current (#661).
	var h_rate: float = 2.4 if spore else 1.8
	vel.x = move_toward(vel.x, horizontal.x, step * h_rate)
	vel.z = move_toward(vel.z, horizontal.z, step * h_rate)
	vel.y = move_toward(vel.y, -sink if not surface_only else 0.0, step * 0.5)
	pos += vel * step
	if surface_only:
		pos.y = target_y
	else:
		pos.y = maxf(target_y, pos.y)
	var fitted: Vector2 = clamp_xz.call(pos.x, pos.z)
	pos.x = fitted.x
	pos.z = fitted.y
	state.position = pos
	state.velocity = vel
	return float(state.life) <= 0.0 or (not surface_only and pos.y <= floor_y + 0.01)
