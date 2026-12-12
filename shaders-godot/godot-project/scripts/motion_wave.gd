class_name MotionWave
extends RefCounted

# LIVING_MOTION §B — scale-free correlation through topological links.
# Agitation and turn intent propagate fish-to-fish instead of tank broadcasts.

const AGITATION_DECAY_DEFAULT: float = 2.6
const MANOEUVRE_WAVE_SPEED_DEFAULT: float = 5.2

static var agitation_decay: float = AGITATION_DECAY_DEFAULT
static var manoeuvre_wave_speed: float = MANOEUVRE_WAVE_SPEED_DEFAULT
const PROPAGATION_BLEND_DEFAULT: float = 0.44
const REFRACTORY_DURATION: float = 0.55
const REFRACTORY_DAMP: float = 0.62
const TURN_INTENT_BLEND: float = 0.38
const TURN_INTENT_DECAY: float = 4.5
const CASCADE_FLOOR: float = 0.04
const CASCADE_HYST: float = 0.03

static var propagation_blend: float = PROPAGATION_BLEND_DEFAULT

static var _music_sweep_prev: float = 0.0
static var _music_phrase_prev: String = ""


static func reset_for_test() -> void:
	_music_sweep_prev = 0.0
	_music_phrase_prev = ""
	agitation_decay = AGITATION_DECAY_DEFAULT
	manoeuvre_wave_speed = MANOEUVRE_WAVE_SPEED_DEFAULT
	propagation_blend = PROPAGATION_BLEND_DEFAULT


static func sync_tuning(cfg: Node) -> void:
	if cfg == null:
		return
	agitation_decay = clampf(float(cfg.get("motion_agitation_decay") if cfg.get("motion_agitation_decay") != null else agitation_decay),
		0.8, 6.0)
	manoeuvre_wave_speed = clampf(float(cfg.get("motion_wave_speed") if cfg.get("motion_wave_speed") != null else manoeuvre_wave_speed),
		2.0, 12.0)
	propagation_blend = clampf(float(cfg.get("motion_propagation_blend") if cfg.get("motion_propagation_blend") != null else propagation_blend),
		0.15, 0.85)


static func uses_wave(f: Node) -> bool:
	if f == null:
		return false
	if f is Fish:
		var ff: Fish = f as Fish
		var sp: String = ff.swim_pattern
		return (sp == "school" or sp == "shoal") and ff.schooling_strength > 0.4
	var sp_v: Variant = f.get("swim_pattern")
	var sch_v: Variant = f.get("schooling_strength")
	var sp_s: String = str(sp_v) if sp_v != null else ""
	var sch: float = float(sch_v) if sch_v != null else 0.0
	return (sp_s == "school" or sp_s == "shoal") and sch > 0.4


static func tick(fish_arr: Array, dt: float) -> void:
	if fish_arr.is_empty():
		return
	var decay_mul: float = exp(-agitation_decay * dt)
	var intent_mul: float = maxf(0.0, 1.0 - TURN_INTENT_DECAY * dt)
	var hop: float = clampf(manoeuvre_wave_speed * dt, 0.0, 1.0)
	var base_blend: float = propagation_blend * hop

	# Fast SoA index path when MindBoidsBuffer holds the live fish snapshot.
	if MindBoidsBuffer.matches_array(fish_arr):
		var n: int = MindBoidsBuffer.count
		var wave_flags: PackedByteArray = MindBoidsBuffer.uses_wave
		var refs: Array = MindBoidsBuffer.fish_refs
		var gfactors: PackedFloat32Array = MindBoidsBuffer.growth_factors
		var topo: PackedInt32Array = MindBoidsBuffer.topo_neighbors
		var n_topo: int = MindBoidsBuffer.N_TOPO
		var have_topo: bool = MindBoidsBuffer.backend != "none"
		var any_active: bool = false
		for i in n:
			if wave_flags[i] == 0:
				continue
			var f_v: Variant = refs[i]
			if f_v is Fish:
				var ff: Fish = f_v as Fish
				var ag: float = ff.motion_agitation
				ff.motion_agitation_snap = ag
				var ag_new: float = maxf(0.0, ag * decay_mul)
				ff.motion_agitation = ag_new
				ff.motion_refractory = maxf(0.0, ff.motion_refractory - dt)
				var ti: Vector3 = ff.motion_turn_intent * intent_mul
				ff.motion_turn_intent = ti
				if ag_new > CASCADE_FLOOR or ti.length_squared() > 1e-5:
					any_active = true
			else:
				if not is_instance_valid(f_v):
					continue
				var ag2: float = float(f_v.motion_agitation)
				f_v.motion_agitation_snap = ag2
				var ag2_new: float = maxf(0.0, ag2 * decay_mul)
				f_v.motion_agitation = ag2_new
				f_v.motion_refractory = maxf(0.0, float(f_v.motion_refractory) - dt)
				var ti2: Vector3 = (f_v.motion_turn_intent as Vector3) * intent_mul
				f_v.motion_turn_intent = ti2
				if ag2_new > CASCADE_FLOOR or ti2.length_squared() > 1e-5:
					any_active = true
		if not have_topo or not any_active:
			return
		var inv_refr: float = 1.0 / REFRACTORY_DURATION
		var cascade_min: float = CASCADE_FLOOR + CASCADE_HYST
		for i in n:
			if wave_flags[i] == 0:
				continue
			var f_v: Variant = refs[i]
			var is_fish: bool = f_v is Fish
			if not is_fish and not is_instance_valid(f_v):
				continue
			var cur_agit: float = (f_v as Fish).motion_agitation if is_fish else float(f_v.motion_agitation)
			var cur_intent: Vector3 = (f_v as Fish).motion_turn_intent if is_fish else (f_v.motion_turn_intent as Vector3)
			var best_agit: float = cur_agit
			var best_intent: Vector3 = cur_intent
			var best_intent_l2: float = cur_intent.length_squared()
			var base: int = i * n_topo
			for t in n_topo:
				var ni: int = topo[base + t]
				if ni < 0:
					continue
				var nf_v: Variant = refs[ni]
				if nf_v is Fish:
					var nff: Fish = nf_v as Fish
					if nff.motion_agitation > best_agit:
						best_agit = nff.motion_agitation
					var n_int: Vector3 = nff.motion_turn_intent
					var n_l2: float = n_int.length_squared()
					if n_l2 > best_intent_l2:
						best_intent = n_int
						best_intent_l2 = n_l2
				elif is_instance_valid(nf_v):
					var n_ag: float = float(nf_v.motion_agitation)
					if n_ag > best_agit:
						best_agit = n_ag
					var n_int2: Vector3 = nf_v.motion_turn_intent as Vector3
					var n_l2b: float = n_int2.length_squared()
					if n_l2b > best_intent_l2:
						best_intent = n_int2
						best_intent_l2 = n_l2b
			var need_agit: bool = best_agit > cur_agit + cascade_min
			var need_intent: bool = best_intent_l2 > 1e-5
			if not need_agit and not need_intent:
				continue
			var cur_refr: float = (f_v as Fish).motion_refractory if is_fish else float(f_v.motion_refractory)
			var refr: float = clampf(cur_refr * inv_refr, 0.0, 1.0)
			var blend: float = base_blend * (1.0 - refr * REFRACTORY_DAMP)
			blend *= lerpf(1.0, 0.62, clampf((gfactors[i] - 0.85) / 0.55, 0.0, 1.0))
			if is_fish:
				var ff2: Fish = f_v as Fish
				blend *= lerpf(0.88, 1.12, ff2._behavior_rng().randf())
				if need_agit:
					ff2.motion_agitation = lerpf(cur_agit, best_agit, blend)
				if need_intent:
					ff2.motion_turn_intent = cur_intent.lerp(best_intent, blend * TURN_INTENT_BLEND)
			else:
				if f_v.has_method("_behavior_rng"):
					blend *= lerpf(0.88, 1.12, f_v._behavior_rng().randf())
				if need_agit:
					f_v.motion_agitation = lerpf(cur_agit, best_agit, blend)
				if need_intent:
					f_v.motion_turn_intent = cur_intent.lerp(best_intent, blend * TURN_INTENT_BLEND)
		return

	# Fallback for subset arrays passed directly by tests.
	for f_v in fish_arr:
		if not is_instance_valid(f_v):
			continue
		if f_v is Fish:
			var ff: Fish = f_v as Fish
			if ff._dying or not uses_wave(ff):
				continue
			ff.motion_agitation_snap = ff.motion_agitation
			ff.motion_agitation = maxf(0.0, ff.motion_agitation * decay_mul)
			ff.motion_refractory = maxf(0.0, ff.motion_refractory - dt)
			ff.motion_turn_intent = ff.motion_turn_intent * intent_mul
		else:
			if f_v.get("_dying") == true or not uses_wave(f_v):
				continue
			f_v.motion_agitation_snap = float(f_v.motion_agitation)
			f_v.motion_agitation = maxf(0.0, float(f_v.motion_agitation) * decay_mul)
			f_v.motion_refractory = maxf(0.0, float(f_v.motion_refractory) - dt)
			f_v.motion_turn_intent = (f_v.motion_turn_intent as Vector3) * intent_mul

	if MindBoidsBuffer.backend == "none":
		return

	for f_v in fish_arr:
		if not is_instance_valid(f_v):
			continue
		if (f_v is Fish and (f_v as Fish)._dying) or (not (f_v is Fish) and f_v.get("_dying") == true):
			continue
		if not uses_wave(f_v):
			continue
		var idx: int = MindBoidsBuffer.index_for(f_v)
		if idx < 0:
			continue
		var best_agit: float = float(f_v.motion_agitation)
		var best_intent: Vector3 = f_v.motion_turn_intent as Vector3
		var best_l2: float = best_intent.length_squared()
		for t in MindBoidsBuffer.N_TOPO:
			var ni: int = MindBoidsBuffer.topo_neighbor_at(idx, t)
			if ni < 0:
				continue
			var nf: Node = MindBoidsBuffer.fish_refs[ni]
			if not is_instance_valid(nf):
				continue
			if float(nf.motion_agitation) > best_agit:
				best_agit = float(nf.motion_agitation)
			var nf_intent: Vector3 = nf.motion_turn_intent as Vector3
			var nl2: float = nf_intent.length_squared()
			if nl2 > best_l2:
				best_intent = nf_intent
				best_l2 = nl2

		var refr: float = clampf(float(f_v.motion_refractory) / REFRACTORY_DURATION, 0.0, 1.0)
		var blend: float = base_blend * (1.0 - refr * REFRACTORY_DAMP)
		var gf: float = (f_v as Fish).growth_factor if f_v is Fish else float(f_v.get("growth_factor") if f_v.get("growth_factor") != null else 1.0)
		blend *= lerpf(1.0, 0.62, clampf((gf - 0.85) / 0.55, 0.0, 1.0))
		if f_v is Fish:
			blend *= lerpf(0.88, 1.12, (f_v as Fish)._behavior_rng().randf())
		elif f_v.has_method("_behavior_rng"):
			blend *= lerpf(0.88, 1.12, f_v._behavior_rng().randf())
		if best_agit > float(f_v.motion_agitation) + CASCADE_FLOOR + CASCADE_HYST:
			f_v.motion_agitation = lerpf(float(f_v.motion_agitation), best_agit, blend)
		if best_l2 > 1e-5:
			f_v.motion_turn_intent = (f_v.motion_turn_intent as Vector3).lerp(best_intent, blend * TURN_INTENT_BLEND)


static func inject_at(fish_arr: Array, origin: Vector3, amount: float,
		turn_away: Vector3 = Vector3.ZERO, salience: float = 1.0) -> Node:
	var best: Node = null
	var best_d2: float = 1e9
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not uses_wave(f_v):
			continue
		var p: Vector3 = f_v.position as Vector3
		var d2: float = Vector2(p.x - origin.x, p.z - origin.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = f_v
	if best == null:
		return null
	var inj: float = clampf(amount * salience, -1.0, 1.0)
	if inj >= 0.0:
		best.motion_agitation = clampf(float(best.motion_agitation) + inj, 0.0, 1.0)
		best.motion_refractory = 0.0
	else:
		best.motion_agitation = clampf(float(best.motion_agitation) + inj, 0.0, 1.0)
	if turn_away.length_squared() > 1e-4:
		var intent: Vector3 = turn_away
		intent.y *= 0.22
		best.motion_turn_intent = intent.normalized() * clampf(absf(inj), 0.2, 1.0)
	return best


static func inject_calm(fish_arr: Array, origin: Vector3, amount: float = 0.35) -> void:
	inject_at(fish_arr, origin, -absf(amount))


static func tick_music_sweep(fish_arr: Array, sweep: float, beat_phase: float,
		phrase_state: String = "", downbeat: bool = false) -> void:
	# CREATURE_MOTION #681 — fire on phrase edges (and bar-line downbeats
	# while the tank is sweeping), not on every sweep-delta tick.
	var phrase_changed: bool = phrase_state != "" and phrase_state != _music_phrase_prev
	if phrase_state != "":
		_music_phrase_prev = phrase_state
	var rising: float = maxf(0.0, sweep - _music_sweep_prev)
	_music_sweep_prev = sweep
	var fire: bool = false
	var inject: float = maxf(rising, sweep * 0.35)
	if phrase_changed and sweep >= 0.15:
		fire = true
		inject = maxf(inject, sweep * 0.55)
	elif downbeat and sweep >= 0.22:
		fire = true
		inject = maxf(inject, 0.18)
	if not fire:
		return
	var leader: Node = null
	var best_lead: float = -1.0
	for f_v in fish_arr:
		if not is_instance_valid(f_v) or f_v.get("_dying") == true:
			continue
		if not uses_wave(f_v):
			continue
		var ls: float = float(f_v.get("lead_score") if f_v.get("lead_score") != null else 0.0)
		if ls > best_lead:
			best_lead = ls
			leader = f_v
	if leader == null:
		return
	var sweep_dir: Vector3 = Vector3(cos(beat_phase), 0.0, sin(beat_phase))
	leader.motion_agitation = clampf(float(leader.motion_agitation) + inject * 0.85, 0.0, 1.0)
	leader.motion_turn_intent = sweep_dir.normalized() * inject


static func agitation_turn_boost(agitation: float) -> float:
	return lerpf(1.0, 1.72, clampf(agitation, 0.0, 1.0))


static func turn_intent_steer(f: Node, effective_max: float) -> Vector3:
	if f == null:
		return Vector3.ZERO
	var intent: Vector3 = f.motion_turn_intent as Vector3
	if intent.length_squared() < 1e-5:
		return Vector3.ZERO
	return intent.normalized() * effective_max \
			* clampf(float(f.motion_agitation), 0.15, 1.0) * 0.62


static func startle_salience_for_distance(dist: float, max_r: float = 9.0) -> float:
	return 1.0 - clampf(dist / maxf(max_r, 0.1), 0.0, 1.0)
