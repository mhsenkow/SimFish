# Batched microfauna swarm.
#
# Replaces the old per-creature `Microfauna` nodes — each a Node3D with several
# child MeshInstance3D pieces and its own per-frame `_process` — with ONE manager
# driving 6 MultiMesh instances (one per morph). ~100 plankton now cost a single
# `_process` (array math) + 6 draw calls instead of ~100 node ticks + hundreds of
# meshes, with the identical drift / bob / boundary / filter / lifespan behaviour
# and look (per-morph emissive material, per-instance colour, body bob + roll).
#
# Pure visual + light ecological hooks (filter intake), exactly as before.

# class_name intentionally omitted — world.gd preloads this as a const
# (`const MicrofaunaSwarm = preload(...)`) so the type resolves without depending
# on the global class-name cache being rescanned. Same pattern as FaunaVoxelBuilder.
extends Node3D

const SCALE_MIN: float = 0.020
const SCALE_MAX: float = 0.038
const DRIFT_SPEED: float = 0.06
const BOB_SPEED: float = 1.4
const BOB_AMP: float = 0.010
const REJITTER_MIN: float = 0.5
const REJITTER_MAX: float = 1.6
const LIFESPAN_S: float = 180.0
const FILTER_PULL_RADIUS: float = 0.6
const FILTER_PULL_STRENGTH: float = 0.55
const FILTER_CONSUME_DIST: float = 0.10
const STEP: float = 1.0 / 30.0
const MORPHS: int = 9
const INSTANCE_CAP: int = 320
const SEED_SHRIMP_MORPH: int = 6
const SCUD_MORPH: int = 7
const MORPH_PLANARIA: int = 8
const SUBSTRATE_DWELL_FRAC: float = 0.32
const SEED_SHRIMP_SUBSTRATE_SHARE: float = 0.42
const SCUD_PLANTED_SHARE: float = 0.10
const PLANARIA_PEST_SHARE: float = 0.035


class Plankton:
	var pos: Vector3 = Vector3.ZERO
	var drift: Vector3 = Vector3.ZERO
	var bob: float = 0.0
	var age: float = 0.0
	var life: float = 180.0
	var jitter_t: float = 0.0
	var scale: float = 0.03
	var morph: int = 0
	var color: Color = Color.WHITE
	var alive: bool = false
	var hop_t: float = 0.0
	var hop_cd: float = 0.0
	var glint: bool = false
	var wake_flash: float = 0.0


var sim: Node = null
var presence: float = 1.0
var _target: int = 0
var _accum: float = 0.0
var _refill_t: float = 0.0
var _plankton: Array = []     # Array[Plankton] — dead slots are recycled
var _alive_count: int = 0
var _mm: Array = []           # Array[MultiMesh]
var _mmi: Array = []          # Array[MultiMeshInstance3D]
var MORPH_BODY: Array = [
	Color8(232, 228, 215), Color8(198, 188, 168), Color8(190, 215, 225),
	Color8(228, 224, 210), Color8(208, 226, 196), Color8(216, 210, 198),
	Color8(210, 206, 188), Color8(196, 178, 142), Color8(208, 202, 188),
]
var MORPH_GLOW: Array = [
	Color8(200, 200, 180), Color8(165, 155, 138), Color8(150, 180, 200),
	Color8(188, 184, 168), Color8(176, 206, 160), Color8(182, 176, 162),
	Color8(178, 172, 148), Color8(168, 150, 118), Color8(182, 176, 158),
]


func _ready() -> void:
	for m in MORPHS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _bake_morph_mesh(m)
		mm.instance_count = INSTANCE_CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _morph_material(m)
		# Generous AABB so the tiny instances aren't frustum-culled wholesale.
		mmi.custom_aabb = AABB(Vector3(-40, -40, -40), Vector3(80, 80, 80))
		add_child(mmi)
		_mm.append(mm)
		_mmi.append(mmi)


func set_target(n: int) -> void:
	_target = maxi(0, n)


func count() -> int:
	return _alive_count


# Immediately populate up to `n` plankton (startup base population).
func seed(n: int) -> void:
	for i in n:
		_spawn_one()


# Spawn a single plankton at an explicit world position. Public so the world's
# shape-aware sampler (and tests) can drive it; morph -1 = random.
func spawn_at(pos: Vector3, morph: int = -1) -> void:
	var p: Plankton = _free_slot()
	p.morph = _roll_spawn_morph(pos) if morph < 0 else (morph % MORPHS)
	p.scale = randf_range(SCALE_MIN, SCALE_MAX)
	p.pos = pos
	p.bob = randf() * TAU
	p.age = randf_range(0.0, LIFESPAN_S * 0.6)
	p.life = LIFESPAN_S
	p.jitter_t = randf_range(REJITTER_MIN, REJITTER_MAX)
	p.drift = _seed_drift()
	p.color = (MORPH_BODY[p.morph] as Color).lerp(Color(randf(), randf(), randf()), 0.06)
	p.glint = randf() < 0.1
	if not p.alive:
		p.alive = true
		_alive_count += 1


var _last_written_alive: int = -1


func _process(dt: float) -> void:
	if sim != null:
		dt *= sim.time_scale
	if dt <= 0.0:
		return
	dt = minf(dt, 0.08)
	_accum += dt
	var steps: int = 0
	while _accum >= STEP and steps < 3:
		_accum -= STEP
		_step(STEP)
		steps += 1
	_refill(dt)
	# Presence: plankton read slightly larger as the swarm fills (matches the
	# old set_swarm_presence(fill) behaviour) — computed here, no per-node calls.
	var fill: float = clampf(float(_alive_count) / maxf(1.0, float(_target)), 0.0, 1.0)
	presence = lerpf(1.0, 1.85, fill)
	var macro: bool = _macro_visible()
	if macro:
		presence *= 1.9
	if steps > 0 or macro or _alive_count != _last_written_alive:
		_write_instances()
		_last_written_alive = _alive_count


func _step(dt: float) -> void:
	var w: Node = FaunaBoundary.world_from_sim(sim) if sim != null else null
	var intake: Vector3 = Vector3.ZERO
	var has_intake: bool = false
	if sim != null and sim.get("filter_intake_pos") != null:
		intake = sim.filter_intake_pos
		has_intake = intake != Vector3.ZERO
	# Phototaxis: real zooplankton rise toward light by day (and sink at night).
	# We bias drift gently upward during daylight so swarms gather in the lit
	# upper column / god-ray shafts, then disperse downward after dark.
	var daylight: float = SimGate.daylight(sim, 1.0)
	var photo_bias: float = (daylight - 0.45) * DRIFT_SPEED * 0.9
	for p: Plankton in _plankton:
		if not p.alive:
			continue
		p.age += dt
		if p.age >= p.life:
			_kill(p)
			continue
		p.hop_cd = maxf(0.0, p.hop_cd - dt)
		var flow_vel: Vector3 = SimGate.sample_flow(w, p.pos)
		var wake_push: Vector3 = Vector3.ZERO
		if w != null and w.has_method("wake_push_at"):
			wake_push = w.wake_push_at(p.pos)
			if wake_push.length_squared() > 0.002 and p.morph == 0 and p.hop_cd <= 0.0:
				p.hop_t = 0.14
				p.hop_cd = randf_range(0.8, 2.0)
				p.drift = wake_push.normalized() * 0.38 + Vector3(0.0, 0.12, 0.0)
		if p.hop_t > 0.0:
			# #294: twitch paths bend slightly instead of jumping in straight segments.
			p.hop_t = maxf(0.0, p.hop_t - dt)
			var bend: Vector3 = Vector3(-p.drift.z, 0.0, p.drift.x) * sin(p.hop_t * 18.0) * 0.35
			p.pos += (p.drift + bend) * dt * 2.6
		elif p.morph == 0 and p.hop_cd <= 0.0 and randf() < dt * 0.07:
			p.hop_t = 0.11
			p.hop_cd = randf_range(1.4, 3.8)
			p.drift = Vector3(randf_range(-1, 1), randf_range(0.15, 0.55), randf_range(-1, 1)) \
				.normalized() * 0.40
		elif p.drift.length_squared() > 1e-6 and p.morph != 1:
			p.drift *= exp(-14.0 * dt)
			if p.drift.length_squared() < 0.0004:
				p.drift = Vector3.ZERO
		if p.drift.length_squared() > 1e-6 and p.hop_t <= 0.0:
			p.pos += p.drift * dt
		p.pos += flow_vel * dt * 0.32
		if wake_push.length_squared() > 0.004 and daylight < 0.22 and _new_moon():
			p.wake_flash = 0.4
		p.wake_flash = maxf(0.0, p.wake_flash - dt)
		if wake_push.length_squared() > 0.001:
			var split := Vector3(-wake_push.z, 0.0, wake_push.x)
			if split.length_squared() > 1e-8:
				var side: float = 1.0 if sin(p.bob + float(p.morph)) >= 0.0 else -1.0
				p.pos += split.normalized() * side * 0.28 * dt
			p.pos += wake_push * dt * 1.7
		else:
			p.pos += wake_push * dt * 0.85
		if daylight > 0.35 and w != null:
			var lit := _lit_glass_dir(w)
			p.pos.x += lit.x * DRIFT_SPEED * 0.7 * dt
			p.pos.z += lit.z * DRIFT_SPEED * 0.7 * dt
		p.pos.y += photo_bias * dt
		p.bob += dt * BOB_SPEED
		if p.morph == 1:
			var hop_phase: float = sin(p.bob * 1.25)
			if hop_phase > 0.55:
				p.pos.y += 0.042 * dt
			else:
				p.pos.y -= 0.026 * dt
		elif p.morph == 2:
			p.pos.x += sin(p.bob * 7.0) * 0.04 * dt
			p.pos.z += cos(p.bob * 5.5) * 0.03 * dt
			p.pos.y += sin(p.bob * 3.0) * BOB_AMP * dt * 2.0
		elif p.morph == SEED_SHRIMP_MORPH:
			# VISUAL_TRUTH #318 — flat-oval bottom scurry along the substrate.
			var bed_y: float = _substrate_y()
			var floor_y: float = bed_y + 0.07
			p.pos.y = lerpf(p.pos.y, floor_y, 1.0 - exp(-dt * 3.4))
			if p.hop_cd <= 0.0 and randf() < dt * 0.14:
				p.hop_t = 0.09
				p.hop_cd = randf_range(0.45, 1.6)
				p.drift = Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)).normalized() * 0.34
			p.pos.x += sin(p.bob * 5.5 + float(p.age) * 0.02) * 0.028 * dt
			p.pos.z += cos(p.bob * 4.8) * 0.024 * dt
		elif p.morph == SCUD_MORPH:
			# VISUAL_TRUTH #321 — amphipod comma: side-swimming arcs among plants.
			p.pos.x += cos(p.bob * 2.4) * 0.05 * dt
			p.pos.z += sin(p.bob * 2.4) * 0.04 * dt
			p.pos.y += sin(p.bob * 1.6) * BOB_AMP * dt * 3.5
		elif p.morph == MORPH_PLANARIA:
			# VISUAL_TRUTH #320 — flat arrow-head glides along the back glass.
			var glass_z: float = _planaria_glass_z(w)
			p.pos.z = lerpf(p.pos.z, glass_z, 1.0 - exp(-dt * 4.2))
			p.pos.x += sin(p.bob * 0.75 + float(p.age) * 0.02) * 0.042 * dt
			var bed: float = _substrate_y() + 0.35
			var surf: float = bed + _water_column_span() * 0.72
			p.pos.y = clampf(p.pos.y + sin(p.bob * 1.1) * 0.018 * dt, bed, surf)
		else:
			p.pos.y += sin(p.bob) * BOB_AMP * dt * 6.0
		if w != null:
			var margin: float = 0.22
			var steer: Vector3 = FaunaBoundary.lateral_push(w, p.pos, margin, 0.55, p.drift)
			steer += FaunaBoundary.vertical_push(w, p.pos, margin * 0.65, 0.38, 0.32, 0.45)
			if steer.length_squared() > 1e-6:
				p.drift += steer * dt * 2.2
				if p.drift.length_squared() > 1e-6:
					p.drift = p.drift.normalized() * DRIFT_SPEED \
						* clampf(p.drift.length() / DRIFT_SPEED, 0.5, 1.4)
		p.jitter_t -= dt
		if p.jitter_t <= 0.0:
			p.drift = _seed_drift()
			p.jitter_t = randf_range(REJITTER_MIN, REJITTER_MAX)
		if has_intake:
			var to_i: Vector3 = intake - p.pos
			var d2: float = to_i.length_squared()
			if d2 < FILTER_PULL_RADIUS * FILTER_PULL_RADIUS:
				if d2 < 1e-8:
					_kill(p)
					continue
				var d: float = sqrt(d2)
				var pull: float = FILTER_PULL_STRENGTH * (1.0 - d / FILTER_PULL_RADIUS) + 0.15
				p.pos += (to_i / d) * pull * dt
				if d < FILTER_CONSUME_DIST:
					_kill(p)
					continue
		if w != null:
			p.pos = FaunaBoundary.clamp_position(w, p.pos, 0.22, 0.04)
		if not p.pos.is_finite():
			_kill(p)


func _kill(p: Plankton) -> void:
	if p.alive:
		p.alive = false
		_alive_count -= 1


func _refill(dt: float) -> void:
	_refill_t = maxf(0.0, _refill_t - dt)
	if _refill_t > 0.0:
		return
	_refill_t = 0.8
	var deficit: int = _target - _alive_count
	if deficit <= 0:
		return
	# Cold start fills faster; steady-state trickles ~4/window like the old loop.
	var burst: int = 16 if _alive_count == 0 else 4
	for i in mini(deficit, burst):
		_spawn_one()


func _spawn_one() -> void:
	var world: Node = get_parent()
	if world == null or not world.has_method("_sample_point_in_tank"):
		return
	for _attempt in 8:
		var pt: Vector3 = world._sample_point_in_tank(
			float(world.SUBSTRATE_DEPTH) + 0.2, float(world.WATER_HEIGHT) - 0.3, 0.35)
		if world.is_inside_tank_volume(pt.x, pt.y, pt.z, 0.35):
			spawn_at(world.clamp_xyz_in_tank(pt, 0.35, 0.04))
			return


func _lit_glass_dir(w: Node) -> Vector3:
	var cfg: Object = w.get("_cfg_node")
	var yaw: float = 0.0
	if cfg != null:
		yaw = (float(cfg.get("light_yaw")) - 0.5) * TAU
	var dir := Vector3(sin(yaw), 0.0, cos(yaw))
	if dir.length_squared() < 1e-6:
		return Vector3(0.0, 0.0, 1.0)
	return dir.normalized()


func _macro_visible() -> bool:
	var world: Node = get_parent()
	if world == null:
		return false
	if bool(world.get_meta("photo_macro", false)):
		return true
	var cfg: Object = world.get("_cfg_node")
	return cfg != null and bool(cfg.get("photo_macro_mode"))


func _speck_color(p: Plankton) -> Color:
	var col: Color = p.color
	var day: float = SimGate.daylight(sim, 1.0)
	if day > 0.55:
		col = col.lerp(Color(0.92, 0.93, 0.86), 0.22)
	var depth_k: float = 0.5
	var world: Node = get_parent()
	if world != null:
		var surface_y: float = float(world.get("WATER_HEIGHT"))
		var bed_y: float = float(world.get("SUBSTRATE_DEPTH"))
		depth_k = clampf((p.pos.y - bed_y) / maxf(0.2, surface_y - bed_y), 0.0, 1.0)
	if depth_k > 0.55:
		col = col.darkened((depth_k - 0.55) * 0.85)
	else:
		col = col.lightened((0.55 - depth_k) * 0.4)
	if p.glint and sin(p.bob * 2.4) > 0.82:
		col = col.lightened(0.62)
	if p.wake_flash > 0.05 and _quiet_night_ok():
		col = Color(0.42, 0.70, 1.0).lerp(col, 1.0 - clampf(p.wake_flash, 0.0, 1.0))
	return col


func _new_moon() -> bool:
	var world: Node = get_parent()
	var day: float = 0.0
	if world != null and world.get("sim") != null:
		var s: Variant = world.sim
		if s != null and s.has_method("sim_day"):
			day = float(s.sim_day())
		elif s != null and s.get("tank_age_s") != null:
			day = float(s.tank_age_s) / 86400.0
	var phase: float = fposmod(day / 29.53, 1.0)
	return phase < 0.08 or phase > 0.92


func _quiet_night_ok() -> bool:
	var world: Node = get_parent()
	if world != null and world.has_method("quiet_magic_enabled"):
		return world.quiet_magic_enabled()
	return true


func _seed_drift() -> Vector3:
	var base := Vector3(randf_range(-1, 1), randf_range(-0.4, 0.4), randf_range(-1, 1))
	if base.length_squared() < 1e-6:
		base = Vector3(1.0, 0.0, 0.0)
	return base.normalized() * DRIFT_SPEED * randf_range(0.7, 1.3)


func _substrate_y() -> float:
	var world: Node = get_parent()
	if world != null and world.get("SUBSTRATE_DEPTH") != null:
		return float(world.SUBSTRATE_DEPTH)
	return 0.0


func _water_column_span() -> float:
	var world: Node = get_parent()
	if world == null:
		return 3.5
	var surface_y: float = float(world.get("WATER_HEIGHT")) \
		if world.get("WATER_HEIGHT") != null else 4.0
	return maxf(0.35, surface_y - _substrate_y())


func _substrate_depth_frac(pos: Vector3) -> float:
	return clampf((pos.y - _substrate_y()) / _water_column_span(), 0.0, 1.0)


func _tank_has_plants() -> bool:
	if sim == null or sim.get("plants") == null:
		return false
	return sim.plants.size() > 0


func _roll_spawn_morph(pos: Vector3) -> int:
	var depth_frac: float = _substrate_depth_frac(pos)
	if depth_frac < SUBSTRATE_DWELL_FRAC and randf() < SEED_SHRIMP_SUBSTRATE_SHARE:
		return SEED_SHRIMP_MORPH
	if _tank_has_plants() and depth_frac > 0.18 and depth_frac < 0.72 \
			and randf() < SCUD_PLANTED_SHARE:
		return SCUD_MORPH
	if _scenario_allows_planaria() and randf() < PLANARIA_PEST_SHARE:
		return MORPH_PLANARIA
	return randi() % 6


func _scenario_allows_planaria() -> bool:
	var world: Node = get_parent()
	if world == null:
		return false
	var cfg: Object = world.get("_cfg_node")
	if cfg != null:
		var preset: String = String(cfg.get("tank_preset")).to_lower()
		if preset in ["polyp_lab", "shrimp_sanctuary", "beginner_sandbox"]:
			return true
		if preset.contains("fishless") or preset.contains("biosphere"):
			return true
	var mulm_v: Variant = world.get("_mulm_voxels")
	if mulm_v is Array and (mulm_v as Array).size() > 70:
		return true
	if world.has_method("hardscape_age_days"):
		var age_days: float = float(world.hardscape_age_days())
		if age_days > 21.0:
			return true
	return false


func _planaria_glass_z(w: Node) -> float:
	if w != null and w.get("TANK_HALF_D") != null:
		return float(w.TANK_HALF_D) - 0.07
	return 0.0


func _free_slot() -> Plankton:
	for p: Plankton in _plankton:
		if not p.alive:
			return p
	var np := Plankton.new()
	_plankton.append(np)
	return np


func _write_instances() -> void:
	var counters: Array = []
	counters.resize(MORPHS)
	counters.fill(0)
	for p: Plankton in _plankton:
		if not p.alive:
			continue
		var m: int = p.morph
		var idx: int = counters[m]
		if idx >= _mm[m].instance_count:
			_grow_morph_capacity(m)
		if not p.pos.is_finite():
			continue
		var s: float = p.scale * presence
		var b := Basis().scaled(Vector3(s, s, s))
		var swim_yaw: float = sin(p.bob * 0.6) * 0.30
		match p.morph:
			SEED_SHRIMP_MORPH:
				b = b.rotated(Vector3.RIGHT, PI * 0.5) \
					.rotated(Vector3.UP, atan2(p.drift.z, p.drift.x + 0.001))
			SCUD_MORPH:
				b = b.rotated(Vector3.FORWARD, PI * 0.5) \
					.rotated(Vector3.UP, swim_yaw + PI * 0.25)
			MORPH_PLANARIA:
				b = b.rotated(Vector3.RIGHT, PI * 0.5) \
					.rotated(Vector3.UP, PI + sin(p.bob * 0.5) * 0.12)
			_:
				b = b.rotated(Vector3.UP, swim_yaw)
		var xform := Transform3D(b, p.pos)
		if not xform.is_finite():
			continue
		_mm[m].set_instance_transform(idx, xform)
		_mm[m].set_instance_color(idx, _speck_color(p))
		counters[m] = idx + 1
	for m in MORPHS:
		_mm[m].visible_instance_count = counters[m]


func _grow_morph_capacity(m: int) -> void:
	# Resizing MultiMesh can drop existing instance data and leave new slots
	# as NaN garbage. Hide, grow, zero the spare capacity, then let the caller
	# rewrite live instances on this same pass.
	var mm: MultiMesh = _mm[m]
	var old_cap: int = mm.instance_count
	var prev_visible: int = mm.visible_instance_count
	mm.visible_instance_count = 0
	mm.instance_count = maxi(old_cap * 2, old_cap + 1)
	var hidden := Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)
	for i in range(mm.instance_count):
		mm.set_instance_transform(i, hidden)
	if prev_visible >= 0:
		mm.visible_instance_count = mini(prev_visible, old_cap)


# Bake a morph's pieces (the same box layout the old Microfauna built) into one
# combined mesh at unit reference scale; per-plankton scale rides the instance
# transform. Geometry only — colour comes from the per-instance buffer.
func _bake_morph_mesh(morph: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var s: float = 1.0
	match morph:
		0:  # copepod: teardrop thorax + paired antennae (#317)
			_append_box(st, Vector3(0, -s * 0.06, s * 0.12), Vector3(s * 0.52, s * 0.62, s * 0.72))
			_append_box(st, Vector3(0, s * 0.18, -s * 0.38), Vector3(s * 0.40, s * 0.48, s * 0.52))
			for xs in [-1.0, 1.0]:
				_append_box(st, Vector3(xs * s * 0.30, s * 0.06, -s * 0.48),
					Vector3(s * 0.10, s * 0.10, s * 0.62))
		1:  # ostracod: bean-shaped bivalve carapace
			_append_box(st, Vector3.ZERO, Vector3(s * 0.88, s * 0.52, s * 0.62))
			_append_box(st, Vector3(0, s * 0.08, 0), Vector3(s * 0.62, s * 0.22, s * 0.42))
		2:  # daphnia: round body + dark eye spot
			_append_box(st, Vector3.ZERO, Vector3(s * 0.82, s * 0.82, s * 0.55))
			_append_box(st, Vector3(s * 0.22, s * 0.12, -s * 0.12), Vector3(s * 0.18, s * 0.18, s * 0.14))
			for xs in [-1.0, 1.0]:
				_append_box(st, Vector3(xs * s * 0.38, 0, s * 0.05),
					Vector3(s * 0.20, s * 0.48, s * 0.55))
		3:  # legacy copepod: head nub + antenna arms
			_append_box(st, Vector3.ZERO, Vector3.ONE * s)
			_append_box(st, Vector3(0, s * 0.15, -s * 0.48), Vector3(s * 0.65, s * 0.55, s * 0.45))
			for xs in [-1.0, 1.0]:
				_append_box(st, Vector3(xs * s * 0.32, s * 0.08, -s * 0.46),
					Vector3(s * 0.16, s * 0.12, s * 0.55))
		4:  # legacy daphnia: side wings + tail
			_append_box(st, Vector3.ZERO, Vector3.ONE * s * 0.92)
			for xs in [-1.0, 1.0]:
				_append_box(st, Vector3(xs * s * 0.42, 0, s * 0.02),
					Vector3(s * 0.25, s * 0.58, s * 0.72))
			_append_box(st, Vector3(0, -s * 0.08, s * 0.62), Vector3(s * 0.14, s * 0.12, s * 0.5))
		6:  # seed shrimp / ostracod scurry: flat-oval carapace on the glass line
			_append_box(st, Vector3.ZERO, Vector3(s * 1.05, s * 0.20, s * 0.58))
			_append_box(st, Vector3(s * 0.36, 0.0, 0.0), Vector3(s * 0.28, s * 0.16, s * 0.36))
		7:  # scud: side-swimming comma (thorax + hooked abdomen)
			_append_box(st, Vector3(s * 0.14, 0.0, 0.0), Vector3(s * 0.58, s * 0.34, s * 0.40))
			_append_box(st, Vector3(-s * 0.34, s * 0.05, 0.0), Vector3(s * 0.42, s * 0.24, s * 0.30))
			_append_box(st, Vector3(-s * 0.52, s * 0.12, s * 0.06), Vector3(s * 0.22, s * 0.14, s * 0.18))
		8:  # planaria (#320): flat arrow-head glider on glass
			_append_box(st, Vector3(s * 0.08, 0.0, 0.0), Vector3(s * 0.52, s * 0.11, s * 0.22))
			_append_box(st, Vector3(s * 0.42, 0.0, 0.0), Vector3(s * 0.38, s * 0.13, s * 0.48))
			_append_box(st, Vector3(-s * 0.34, 0.0, 0.0), Vector3(s * 0.20, s * 0.09, s * 0.16))
		_:  # legacy larval: segmented chain + side fins
			_append_box(st, Vector3.ZERO, Vector3.ONE * s * 0.88)
			for i in 3:
				_append_box(st, Vector3(0, 0, -s * 0.16 + i * s * 0.34),
					Vector3(s * (0.78 - i * 0.16), s * (0.72 - i * 0.14), s * 0.46))
			for xs in [-1.0, 1.0]:
				_append_box(st, Vector3(xs * s * 0.30, 0, s * 0.28),
					Vector3(s * 0.13, s * 0.10, s * 0.42))
	return st.commit()


func _append_box(st: SurfaceTool, pos: Vector3, size: Vector3) -> void:
	st.append_from(VoxelMat.get_box(size), 0, Transform3D(Basis(), pos))


func _morph_material(m: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.emission_enabled = true
	mat.emission = MORPH_GLOW[m]
	mat.emission_energy_multiplier = 0.55
	return mat
