# Pearling, bubble entrainment, eddy orbits, debris crumbs, and care micro-fx
# (VISUAL_TRUTH #055–#056, #332, #337–#338, #340, #343–#346, #349–#351).
class_name ParticleMicroFx
extends RefCounted

const BUBBLE_COLUMN_RADIUS: float = 0.30
const ENTRAINMENT_LIFT: float = 0.42

const PEARLING_HOLD_S: float = 1.15
const PEARLING_MIN_GROW_S: float = 0.28

const EDDY_RADIUS: float = 0.28
const EDDY_ORBIT_SPEED: float = 0.55

const CO2_MIST_DISSOLVE_START: float = 0.38
const CO2_MIST_DISSOLVE_END: float = 0.78
const GRAZING_DOT_SPACING: float = 0.046
const TANNIN_WISP_REACH: float = 0.58
const TANNIN_WISP_AGE_DAYS: float = 10.0
const FILM_SPECK_OUTFLOW_PULL: float = 0.42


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


## Bacterial-bloom floc: 3–5 soft translucent cells that shear in flow (#332).
static func spawn_floc_clump_specs(origin: Vector3, flow_vel: Vector3,
		rng_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 33217
	var count: int = rng.randi_range(3, 5)
	var flow_h := Vector2(flow_vel.x, flow_vel.z)
	var flow_strength: float = flow_h.length()
	var flow_dir := Vector2.ZERO
	if flow_h.length_squared() > 1e-6:
		flow_dir = flow_h / flow_strength
	var lateral := Vector2(-flow_dir.y, flow_dir.x)
	var specs: Array[Dictionary] = []
	for _i in count:
		var cluster_h: Vector2 = lateral * rng.randf_range(-0.10, 0.10) \
				+ flow_dir * rng.randf_range(-0.06, 0.08)
		var cell_pos: Vector3 = origin + Vector3(
			cluster_h.x, rng.randf_range(-0.045, 0.055), cluster_h.y)
		var shear: float = lerpf(0.32, 1.0, clampf(flow_strength / 0.48, 0.0, 1.0))
		var sep_h: Vector2 = lateral * rng.randf_range(-1.0, 1.0) * shear * 0.15
		specs.append({
			"position": cell_pos,
			"velocity": flow_vel * (0.50 + rng.randf_range(0.0, 0.40)) \
					+ Vector3(sep_h.x, rng.randf_range(-0.012, 0.022), sep_h.y),
			"life_s": rng.randf_range(4.0, 7.5),
			"radius": rng.randf_range(0.020, 0.050),
			"opacity": rng.randf_range(0.12, 0.26),
			"shear_weight": shear,
			"translucent": true,
		})
	return specs


## CO2 diffuser micro-bubble: rises, shrinks, and dissolves mid-column (#338).
static func step_co2_mist_bubble(pos: Vector3, radius: float, dt: float,
		surface_y: float) -> Dictionary:
	var out := {
		"position": pos,
		"radius": radius,
		"velocity": Vector3.ZERO,
		"opacity": 1.0,
		"alive": radius > 0.0012,
	}
	if dt <= 0.0 or radius <= 0.0012:
		out["alive"] = false
		return out
	var rise: float = lerpf(0.11, 0.26, smoothstep(0.002, 0.014, radius))
	var vel := Vector3.ZERO
	vel.y = rise
	var next_pos: Vector3 = pos + vel * dt
	var column_h: float = maxf(surface_y - pos.y, 0.12)
	var rise_frac: float = clampf((next_pos.y - pos.y) / column_h, 0.0, 1.0)
	var dissolve_k: float = smoothstep(
		CO2_MIST_DISSOLVE_START, CO2_MIST_DISSOLVE_END, rise_frac)
	var shrink: float = 1.0 - dt * lerpf(0.15, 3.4, dissolve_k)
	var next_r: float = maxf(0.0, radius * shrink)
	var alive: bool = next_r > 0.0012 and next_pos.y < surface_y - 0.008
	out["position"] = next_pos
	out["radius"] = next_r
	out["velocity"] = vel
	out["opacity"] = clampf(1.0 - dissolve_k * 0.92, 0.0, 1.0)
	out["alive"] = alive
	return out


## Faint dotted waste trail specs along a snail glass path (#344).
static func snail_grazing_dot_specs(path_points: Array[Vector3]) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	if path_points.size() < 2:
		return specs
	var traveled: float = 0.0
	var next_dot: float = GRAZING_DOT_SPACING * 0.55
	for i in range(1, path_points.size()):
		var a: Vector3 = path_points[i - 1]
		var b: Vector3 = path_points[i]
		var seg: Vector3 = b - a
		var seg_len: float = seg.length()
		if seg_len < 1e-5:
			continue
		var dir: Vector3 = seg / seg_len
		var seg_start: float = traveled
		traveled += seg_len
		while next_dot <= traveled:
			var along: float = next_dot - seg_start
			var p: Vector3 = a + dir * along
			specs.append({
				"position": p,
				"radius": 0.0032,
				"opacity": 0.20,
				"life_s": 14.0,
				"kind": "grazing_dot",
			})
			next_dot += GRAZING_DOT_SPACING
	return specs


## 2–3 drifting leaf chips that settle as litter (#345).
static func spawn_leaf_fragment_specs(shed_pos: Vector3, flow_vel: Vector3,
		rng_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 34511
	var count: int = rng.randi_range(2, 3)
	var specs: Array[Dictionary] = []
	for _i in count:
		specs.append({
			"position": shed_pos + Vector3(
				rng.randf_range(-0.08, 0.08),
				rng.randf_range(0.0, 0.06),
				rng.randf_range(-0.08, 0.08)),
			"velocity": Vector3(
				flow_vel.x * rng.randf_range(0.25, 0.55) + rng.randf_range(-0.04, 0.04),
				-rng.randf_range(0.010, 0.035),
				flow_vel.z * rng.randf_range(0.25, 0.55) + rng.randf_range(-0.04, 0.04)),
			"life_s": rng.randf_range(7.5, 13.0),
			"radius": rng.randf_range(0.016, 0.030),
			"settle_weight": rng.randf_range(0.65, 1.0),
			"brown_t": rng.randf_range(0.40, 0.72),
			"kind": "leaf_fragment",
		})
	return specs


## New-wood tannin tendril strength (shader wisps, not water pigment) (#346).
static func wood_tannin_wisp_strength(wood_age_days: float, dist_from_wood: float) -> float:
	var age_w: float = 1.0 - clampf(wood_age_days / TANNIN_WISP_AGE_DAYS, 0.0, 1.0)
	if age_w <= 0.001 or dist_from_wood >= TANNIN_WISP_REACH:
		return 0.0
	var spatial: float = 1.0 - dist_from_wood / TANNIN_WISP_REACH
	spatial *= spatial
	return age_w * spatial * 0.36


## Water-change refill swirl + bubble burst at the pour point (#349).
static func spawn_pour_swirl_specs(pour_pos: Vector3, rng_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 34903
	var specs: Array[Dictionary] = []
	var swirl_n: int = rng.randi_range(4, 7)
	for _i in swirl_n:
		var ang: float = rng.randf_range(0.0, TAU)
		var ring: float = rng.randf_range(0.035, 0.13)
		var tangent := Vector3(-sin(ang), 0.0, cos(ang))
		specs.append({
			"kind": "pour_swirl",
			"position": pour_pos + Vector3(cos(ang) * ring, rng.randf_range(-0.02, 0.05), sin(ang) * ring),
			"velocity": tangent * rng.randf_range(0.22, 0.58) \
					+ Vector3(0.0, rng.randf_range(0.01, 0.06), 0.0),
			"life_s": rng.randf_range(0.55, 1.25),
			"radius": rng.randf_range(0.005, 0.012),
			"opacity": rng.randf_range(0.32, 0.62),
			"phase": ang,
		})
	var burst_n: int = rng.randi_range(2, 4)
	for _j in burst_n:
		specs.append({
			"kind": "pour_burst",
			"position": pour_pos + Vector3(
				rng.randf_range(-0.05, 0.05),
				rng.randf_range(0.02, 0.08),
				rng.randf_range(-0.05, 0.05)),
			"velocity": Vector3(
				rng.randf_range(-0.06, 0.06),
				rng.randf_range(0.14, 0.38),
				rng.randf_range(-0.06, 0.06)),
			"life_s": rng.randf_range(0.18, 0.42),
			"radius": rng.randf_range(0.008, 0.022),
			"opacity": rng.randf_range(0.45, 0.85),
		})
	return specs


## Brief particle wake along a care-tool sweep (#350).
static func spawn_tool_wake_specs(tool_pos: Vector3, tool_vel: Vector3,
		rng_seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 35009
	var vel_h := Vector2(tool_vel.x, tool_vel.z)
	var back_h := Vector2(0.0, 1.0)
	var speed: float = vel_h.length()
	if vel_h.length_squared() > 1e-6:
		back_h = -vel_h / speed
	var side_h := Vector2(-back_h.y, back_h.x)
	var count: int = rng.randi_range(3, 6)
	var specs: Array[Dictionary] = []
	for _i in count:
		var trail: float = rng.randf_range(0.05, 0.22)
		var off_h: Vector2 = back_h * trail + side_h * rng.randf_range(-0.08, 0.08)
		specs.append({
			"position": tool_pos + Vector3(off_h.x, rng.randf_range(-0.03, 0.04), off_h.y),
			"velocity": Vector3(
				tool_vel.x * rng.randf_range(0.15, 0.45) + rng.randf_range(-0.05, 0.05),
				rng.randf_range(-0.02, 0.03),
				tool_vel.z * rng.randf_range(0.15, 0.45) + rng.randf_range(-0.05, 0.05)),
			"life_s": rng.randf_range(0.35, 0.85),
			"radius": rng.randf_range(0.004, 0.011),
			"opacity": rng.randf_range(0.25, 0.55),
			"kind": "tool_wake",
		})
	return specs


## Surface film dust speck slides on surface velocity toward outflow (#351).
static func step_surface_film_speck(pos: Vector3, surface_vel: Vector2, outflow_pos: Vector3,
		dt: float) -> Vector3:
	if dt <= 0.0:
		return pos
	var drift := Vector3(surface_vel.x, 0.0, surface_vel.y) * dt
	var to_out := Vector2(outflow_pos.x - pos.x, outflow_pos.z - pos.z)
	var dist: float = to_out.length()
	if dist > 1e-4:
		var inv: float = 1.0 / dist
		var pull: float = FILM_SPECK_OUTFLOW_PULL * dt * minf(dist, 0.38)
		drift.x += to_out.x * inv * pull
		drift.z += to_out.y * inv * pull
	var next_pos: Vector3 = pos + drift
	next_pos.y = pos.y
	return next_pos