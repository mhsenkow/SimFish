# Pearling, bubble entrainment, eddy orbits, and feed crumbs (VISUAL_TRUTH #055–#056, #337, #340, #343).
class_name ParticleMicroFx
extends RefCounted

const BUBBLE_COLUMN_RADIUS: float = 0.30
const ENTRAINMENT_LIFT: float = 0.42

const PEARLING_HOLD_S: float = 1.15
const PEARLING_MIN_GROW_S: float = 0.28

const EDDY_RADIUS: float = 0.28
const EDDY_ORBIT_SPEED: float = 0.55


## Size-dependent buoyancy rise + gentle lateral wobble (#055).
static func pearling_rise_velocity(radius: float, time_s: float, phase: float) -> Vector3:
	var r: float = clampf(radius, 0.004, 0.05)
	var rise: float = lerpf(0.07, 0.30, smoothstep(0.006, 0.038, r))
	var wob_amp: float = r * lerpf(1.2, 2.4, smoothstep(0.008, 0.04, r))
	var t1: float = time_s * (1.15 + fposmod(phase, 1.0) * 0.35) + phase * TAU
	var t2: float = time_s * (0.92 + fposmod(phase * 1.37, 1.0) * 0.22) + phase * 5.11
	return Vector3(
		sin(t1 * 2.05) * wob_amp,
		rise + sin(t2 * 0.85) * r * 0.35,
		cos(t1 * 1.73) * wob_amp * 0.86)


## Hold on the leaf, then release when flow gusts (#337; pairs 055).
static func pearling_should_detach(grow_s: float, flow_gust: float) -> bool:
	if grow_s < PEARLING_MIN_GROW_S or grow_s < PEARLING_HOLD_S:
		return false
	var overdue: float = grow_s - PEARLING_HOLD_S
	var gust_need: float = lerpf(0.28, 0.10, clampf(overdue / 2.5, 0.0, 1.0))
	return flow_gust >= gust_need


## Upward draw within ~0.3 of aerator / bubble columns (#056).
static func bubble_column_entrainment(mote_pos: Vector3, column_origins: Array[Vector3]) -> Vector3:
	var lift := Vector3.ZERO
	for col in column_origins:
		var dx: float = mote_pos.x - col.x
		var dz: float = mote_pos.z - col.z
		var horiz: float = sqrt(dx * dx + dz * dz)
		if horiz > BUBBLE_COLUMN_RADIUS:
			continue
		var band: float = 1.0 - horiz / BUBBLE_COLUMN_RADIUS
		band *= band
		if mote_pos.y > col.y + 0.55:
			continue
		var height_fade: float = smoothstep(col.y + 0.5, col.y - 0.12, mote_pos.y)
		lift.y += ENTRAINMENT_LIFT * band * height_fade
		if horiz > 1e-4:
			var inv: float = 1.0 / horiz
			lift.x += (-dx * inv) * band * 0.065
			lift.z += (-dz * inv) * band * 0.065
	return lift


## Brief wake eddies behind hardscape rocks (#343).
static func hardscape_eddy_velocity(mote_pos: Vector3, flow_vel: Vector3,
		rock_centers: Array[Vector3]) -> Vector3:
	var flow_h := Vector2(flow_vel.x, flow_vel.z)
	if flow_h.length_squared() < 1e-6:
		return Vector3.ZERO
	var flow_dir: Vector2 = flow_h.normalized()
	var side := Vector2(-flow_dir.y, flow_dir.x)
	var curl := Vector3.ZERO
	var reach: float = EDDY_RADIUS * 1.55
	for rock in rock_centers:
		var to_mote := Vector2(mote_pos.x - rock.x, mote_pos.z - rock.z)
		var dist: float = to_mote.length()
		if dist > reach or dist < 1e-5:
			continue
		var along: float = to_mote.dot(flow_dir)
		if along > 0.04:
			continue
		var aside: float = absf(to_mote.dot(side))
		if aside > EDDY_RADIUS * 1.15:
			continue
		var band: float = (1.0 - dist / reach) * smoothstep(0.05, -0.2, along)
		var orbit_sign: float = signf(to_mote.dot(side))
		if absf(orbit_sign) < 0.5:
			orbit_sign = 1.0
		curl.x += side.x * orbit_sign * EDDY_ORBIT_SPEED * band
		curl.z += side.y * orbit_sign * EDDY_ORBIT_SPEED * band
		var inward: float = band * 0.14
		curl.x += (-to_mote.x / dist) * inward
		curl.z += (-to_mote.y / dist) * inward
	return curl.limit_length(0.62)


## 2–3 drifting crumb specs from a pellet strike (#340).
static func spawn_pellet_crumb_specs(strike_pos: Vector3, strike_dir: Vector3,
		rng_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var count: int = rng.randi_range(2, 3)
	var dir_h := Vector2(strike_dir.x, strike_dir.z)
	if dir_h.length_squared() < 1e-6:
		dir_h = Vector2(0.0, 1.0)
	else:
		dir_h = dir_h.normalized()
	var lateral := Vector2(-dir_h.y, dir_h.x)
	var specs: Array[Dictionary] = []
	for _i in count:
		var along: float = rng.randf_range(0.04, 0.16)
		var off_h: Vector2 = dir_h * along + lateral * rng.randf_range(-0.12, 0.12)
		specs.append({
			"position": strike_pos + Vector3(off_h.x, rng.randf_range(-0.025, 0.045), off_h.y),
			"velocity": Vector3(
				rng.randf_range(-0.09, 0.09),
				-rng.randf_range(0.008, 0.038),
				rng.randf_range(-0.09, 0.09)),
			"life_s": rng.randf_range(2.2, 3.6),
			"radius": rng.randf_range(0.007, 0.015),
			"chase_weight": rng.randf_range(0.55, 1.0),
		})
	return specs