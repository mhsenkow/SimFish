# Detritus particle. Spawned by every creature in the tank: fish drop the
# largest particles, shrimp drop medium ones (lighter color because they eat
# plants), snails drop tiny pellets. All fall to the substrate, deposit their
# nutrient_value there, and persist briefly before despawning.
#
# Other creatures can claim a waste particle as food via SimDriver._claim_waste.
# When claimed, the particle is consumed (no nutrient deposit) and the eater
# gains its nutrient_value as energy/food.

extends Node3D
class_name WasteParticle

const FALL_SPEED: float = 0.6
const MAX_LIFE: float = 30.0
# VISUAL_TRUTH #348 — mold ramps after this many sim seconds (food life extended below).
const MOLD_WHISKER_AGE_S: float = 60.0
const FOOD_MAX_LIFE_S: float = MOLD_WHISKER_AGE_S + 24.0
# VISUAL_TRUTH #330 — brief string trail after fish waste spawns.
const STRINGY_TRAIL_LIFE_S: float = 2.75
const KIND_FISH: int = 0
const KIND_SHRIMP: int = 1
const KIND_SNAIL: int = 2
const KIND_FOOD: int = 3
const KIND_PLANT: int = 4

# Player-dropped food variants (only meaningful when kind == KIND_FOOD).
const FOOD_SUB_FLAKE: int = 0   # floats on surface — top feeders rush
const FOOD_SUB_PELLET: int = 1  # sinks to substrate — bottom feeders
const FOOD_SUB_WORM: int = 2    # mid-water wriggle — carnivores frenzy
const FOOD_SUB_WAFER: int = 3   # slow sink — herbivores / algae grazers
const FOOD_SUB_BLOODWORM: int = 4  # frozen bloodworm chains — carnivore treat

const WAFER_MIN_RADIUS_FRAC: float = 0.16

var nutrient_value: float = 0.2
var substrate_top_y: float = 1.6
var kind: int = KIND_FISH
var food_subtype: int = FOOD_SUB_PELLET
var voxel_size: float = 0.12
var settled: bool = false
# Set by WastePhysicsBatch when the packed integrator lands the particle;
# tick() then runs the settle + substrate deposit.
var batch_landed: bool = false
var _life: float = 0.0
var _settle_timer: float = 0.0
var last_deposit_amount: float = 0.0
# Holistic #121 — optional meal-chain id so transfers stay on one diagnostic trail.
var meal_chain_id: int = -1
# Cached tank World node. tick() ran a string-path node lookup every tick for
# every particle (up to ~240 × the sim rate); the World ref is stable for the
# particle's life, so resolve it once.
var _world: Node = null
var _batch_slot: int = WasteParticleBatch.SLOT_NONE
var _vis_color: Color = Color.WHITE
var _interp_from: Vector3 = Vector3.ZERO
var _interp_to: Vector3 = Vector3.ZERO
var _was_camera_visible: bool = true
var _food_fade: float = 0.0
var _pellet_trailed: bool = false
var _pellet_bouncing: bool = false
var _pellet_bounce_spent: bool = false
var _pellet_bounce_vy: float = 0.0
var _fallback_mesh: MeshInstance3D = null
var _wafer_radius_frac: float = 1.0
var _wafer_start_nv: float = 0.55
var _worm_segments: Array[MeshInstance3D] = []
# VISUAL_TRUTH #330 — rare elongated fish-waste read (see stringy_trail_scale).
var is_stringy: bool = false
var _stringy_segments: Array[MeshInstance3D] = []


func prepare_for_pool() -> void:
	_life = 0.0
	_settle_timer = 0.0
	settled = false
	batch_landed = false
	last_deposit_amount = 0.0
	meal_chain_id = -1
	_pellet_bouncing = false
	_pellet_bounce_spent = false
	_pellet_bounce_vy = 0.0
	_pellet_trailed = false
	_wafer_radius_frac = 1.0
	_wafer_start_nv = 0.55
	is_stringy = false
	_clear_worm_segments()
	_clear_stringy_segments()
	_release_batch_slot()
	_hide_fallback_mesh()
	visible = false
	scale = Vector3.ONE


# ---- Save / load ----

func to_save_dict() -> Dictionary:
	return {
		"pos": SaveHelpers.vec3_to_array(global_position),
		"nutrient_value": nutrient_value,
		"substrate_top_y": substrate_top_y,
		"kind": kind,
		"food_subtype": food_subtype,
		"settled": settled,
		"life": _life,
		"settle_timer": _settle_timer,
	}


func apply_save_dict(d: Dictionary) -> void:
	# init() builds the visual + sets kind/value; we re-call it then patch
	# the dynamic settle state.
	init(float(d.get("nutrient_value", 0.2)),
		float(d.get("substrate_top_y", 1.6)),
		int(d.get("kind", KIND_FISH)),
		int(d.get("food_subtype", FOOD_SUB_PELLET)))
	settled = not not d.get("settled", false)
	_life = float(d.get("life", 0.0))
	_settle_timer = float(d.get("settle_timer", 0.0))


func init(value: float, top_y: float, particle_kind: int = KIND_FISH,
		subtype: int = FOOD_SUB_PELLET) -> void:
	nutrient_value = value
	substrate_top_y = top_y
	kind = particle_kind
	food_subtype = subtype
	var color: Color
	match kind:
		KIND_SHRIMP:
			voxel_size = 0.08
			color = Color8(95, 80, 50)  # olive-brown, plant-fed
		KIND_SNAIL:
			voxel_size = 0.05
			color = Color8(40, 32, 22)  # tiny dark pellet
		KIND_FOOD:
			match food_subtype:
				FOOD_SUB_FLAKE:
					voxel_size = 0.11
					color = Color8(255, 235, 120)
				FOOD_SUB_WORM, FOOD_SUB_BLOODWORM:
					voxel_size = 0.13
					color = Color8(220, 70, 55) if food_subtype == FOOD_SUB_WORM \
						else Color8(196, 42, 38)
				FOOD_SUB_WAFER:
					voxel_size = 0.30
					color = Color8(150, 230, 95)
					_wafer_radius_frac = 1.0
					_wafer_start_nv = value
				_:
					voxel_size = 0.22
					color = Color8(255, 200, 110)  # sinking pellet — bright enough to spot
		KIND_PLANT:
			voxel_size = 0.10
			color = Color8(92, 78, 43)
		_:
			var diet: int = int(value * 17.0) % 3
			if diet == 0:
				voxel_size = 0.16
				color = Color8(78, 92, 48)
			elif diet == 1:
				voxel_size = 0.09
				color = Color8(42, 28, 22)
			else:
				voxel_size = 0.12
				color = Color8(70, 52, 32)
	_vis_color = color
	if kind == KIND_FOOD:
		_release_batch_slot()
		_reset_motion_interp()
		_push_visual()
		return
	_roll_stringy_waste()
	_claim_batch_slot()
	_reset_motion_interp()
	_push_visual()


func _effective_max_life() -> float:
	return FOOD_MAX_LIFE_S if kind == KIND_FOOD else MAX_LIFE


# VISUAL_TRUTH #330 — elongated 2–3 segment proportions for stringy fish waste.
func stringy_trail_scale(reduced_motion: bool) -> Vector3:
	if reduced_motion or not is_stringy:
		return Vector3.ONE
	var seg_n: float = 2.0
	if fmod(position.x * 11.3 + position.z * 7.7 + nutrient_value * 3.1, 1.0) >= 0.48:
		seg_n = 3.0
	var thin: float = 0.40
	return Vector3(thin, thin * 0.88, 0.78 * seg_n)


func _stringy_active() -> bool:
	return is_stringy \
		and not AccessibilityRuntime.reduced_motion_enabled() \
		and _life < STRINGY_TRAIL_LIFE_S


func _roll_stringy_waste() -> void:
	is_stringy = false
	if kind != KIND_FISH or AccessibilityRuntime.reduced_motion_enabled():
		return
	var h: float = fposmod(nutrient_value * 113.0 + global_position.x * 17.0, 1.0)
	is_stringy = h < 0.065


# VISUAL_TRUTH #333 — slow bed tumble toward calm corners (low-flow pockets).
func floor_drift_step(dt: float, flow_xz: Vector2) -> void:
	if not settled or AccessibilityRuntime.reduced_motion_enabled():
		return
	var flow_mag: float = flow_xz.length()
	var drift_dir := Vector2.ZERO
	if flow_mag > 0.014:
		drift_dir = -flow_xz / flow_mag
	else:
		drift_dir = Vector2(
			sin(_settle_timer * 2.0 + position.x * 1.4),
			cos(_settle_timer * 1.7 + position.z * 1.2))
	var corner := Vector2(signf(position.x), signf(position.z))
	if corner.is_zero_approx():
		corner = Vector2(1.0, 1.0)
	corner = corner.normalized()
	var tumble := Vector2(
		sin(_settle_timer * 3.1 + position.z * 1.9),
		cos(_settle_timer * 2.5 + position.x * 1.6))
	var xz := (drift_dir * 0.024 + corner * 0.012 \
		+ tumble * 0.009) * maxf(dt, 0.0)
	position.x += xz.x
	position.z += xz.y


# VISUAL_TRUTH #348 — 0…1 mold whisker strength on neglected food.
func mold_whisker_factor() -> float:
	if kind != KIND_FOOD or _life <= MOLD_WHISKER_AGE_S:
		return 0.0
	return clampf((_life - MOLD_WHISKER_AGE_S) / 20.0, 0.0, 1.0)


func _food_display_color() -> Color:
	var c: Color = _vis_color
	var mold: float = mold_whisker_factor()
	if mold > 0.0:
		var whisker: Color = Color8(228, 232, 218)
		var halo: Color = Color8(196, 202, 188)
		var wobble: float = 0.5 + 0.5 * sin(_life * 4.0 + position.x * 2.7)
		c = c.lerp(whisker, mold * 0.64)
		c = c.lerp(halo, mold * 0.22 * wobble)
	if _food_fade > 0.0:
		c = c.lerp(Color(0.45, 0.44, 0.42), _food_fade)
	return c


# Called by SimDriver each tick. Returns true if the particle should be removed.
func tick(dt: float, substrate: SubstrateGrid) -> bool:
	_interp_from = position
	_life += dt
	var life_cap: float = _effective_max_life()
	if kind == KIND_FOOD and _life >= life_cap * 0.82:
		_food_fade = clampf((_life - life_cap * 0.82) / (life_cap * 0.18), 0.0, 1.0)
		_apply_food_expire_visual()
	if _life >= life_cap:
		return true
	var w: Node = _resolve_world()
	var sim_n: Variant = w.get("sim") if w != null else null
	if not settled:
		var skip_batch_physics: bool = false
		if sim_n != null and bool(sim_n.get("_waste_physics_batched")) and kind != KIND_FOOD:
			skip_batch_physics = true
		var floor_y: float = substrate_top_y
		if w != null and w.has_method("column_surface_y"):
			floor_y = w.column_surface_y(position.x, position.z)
		if not skip_batch_physics:
			var can_fall: bool = true
			var fall_rate: float = FALL_SPEED
			if _pellet_bouncing:
				_pellet_bounce_vy -= 5.5 * dt
				position.y += _pellet_bounce_vy * dt
				if position.y <= floor_y + voxel_size * 0.5:
					position.y = floor_y + voxel_size * 0.5
					_pellet_bouncing = false
					_pellet_bounce_vy = 0.0
				else:
					_interp_to = position
					_push_visual()
					if w != null and w.has_method("clamp_xyz_in_tank"):
						global_position = w.clamp_xyz_in_tank(global_position, 0.18, voxel_size * 0.5)
					return false
			if kind == KIND_FOOD:
				var surf_y: float = _food_surface_y(w)
				var feeder_pull: float = 0.0
				if sim_n != null and sim_n.has_method("feeders_near"):
					feeder_pull = float(sim_n.feeders_near(global_position, 1.8))
				var float_bonus: float = feeder_pull * 10.0
				var motion_k: float = 0.0 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
				match food_subtype:
					FOOD_SUB_FLAKE:
						var soaked: float = clampf(_life / 8.0, 0.0, 1.0)
						if _life < 8.0 + float_bonus:
							can_fall = false
							position.y = maxf(position.y, surf_y + 0.04)
							position.y += sin(_life * 4.2) * 0.02 * dt * motion_k
							position.x += sin(_life * 1.6 + position.z) * 0.06 * dt * motion_k
							position.z += cos(_life * 1.3 + position.x) * 0.06 * dt * motion_k
						elif motion_k > 0.0:
							position.x += sin(_life * 2.6 + position.z * 2.1) * 0.085 * dt
							position.z += cos(_life * 2.1 + position.x * 1.7) * 0.085 * dt
							fall_rate = FALL_SPEED * lerpf(0.5, 1.4, clampf((_life - 8.0) / 5.0, 0.0, 1.0))
						var rock: float = sin(_life * 3.4) * motion_k
						if _fallback_mesh != null:
							_fallback_mesh.rotation.x = rock * 1.15
							var face: Color = Color8(255, 235, 120)
							var edge: Color = Color8(196, 150, 62)
							_vis_color = face.lerp(edge, absf(rock)).lerp(Color(0.45, 0.38, 0.22), soaked * 0.45)
					FOOD_SUB_WORM, FOOD_SUB_BLOODWORM:
						if _life < 12.0:
							can_fall = false
							var hop: float = sin(_life * 9.0)
							if hop > 0.65:
								position.y += 0.35 * dt
								position.x += sin(_life * 4.0) * 0.2 * dt
							position.z += cos(_life * 3.2) * 0.08 * dt
						if motion_k > 0.0:
							var wrig: Vector3 = _worm_wriggle_offset(dt)
							position += wrig
					FOOD_SUB_WAFER:
						if _life < 6.0:
							can_fall = false
							position.y = maxf(position.y, surf_y + 0.035)
							position.y += sin(_life * 2.0) * 0.012 * dt
						fall_rate = FALL_SPEED * 0.32
					_:
						fall_rate = FALL_SPEED * 1.35
						if _life < 1.0 and not _pellet_trailed:
							_pellet_trailed = true
							_spawn_pellet_bubbles()

			if can_fall:
				# Food sinks through moving water: carried by the current and
				# settling at its own rate. A flake caught in the filter's
				# stream travels the tank before it lands - and the fish chase
				# it there. The intake's pull is the field's own sink.
				var water_v := Vector3.ZERO
				if w != null and w.has_method("sample_flow"):
					water_v = w.sample_flow(global_position)
				var wander: Vector2 = Vector2(
					sin(_life * 2.3 + position.x * 0.4) * 0.03,
					sin(_life * 1.9 + position.z * 0.4 + 1.3) * 0.03)
				if kind == KIND_FOOD and food_subtype == FOOD_SUB_PELLET:
					wander = Vector2.ZERO
				position += (water_v + Vector3(wander.x, -fall_rate, wander.y)) * dt

		if batch_landed or position.y <= floor_y + voxel_size * 0.5:
			if kind == KIND_FOOD and food_subtype == FOOD_SUB_PELLET and not _pellet_bouncing \
					and not _pellet_bounce_spent and not AccessibilityRuntime.reduced_motion_enabled():
				_pellet_bounce_spent = true
				position.y = floor_y + voxel_size * 0.5 + 0.01
				_pellet_bouncing = true
				_pellet_bounce_vy = 0.28
				_interp_to = position
				_push_visual()
				if w != null and w.has_method("clamp_xyz_in_tank"):
					global_position = w.clamp_xyz_in_tank(global_position, 0.18, voxel_size * 0.5)
				return false
			position.y = floor_y + voxel_size * 0.5
			settled = true
			batch_landed = false
			var deposit: float = nutrient_value
			if substrate != null:
				var n_total: float = substrate.total_above_baseline()
				if n_total > 6.0:
					deposit *= 0.55
			last_deposit_amount = deposit
			if kind == KIND_PLANT and substrate.has_method("deposit_litter_at"):
				substrate.deposit_litter_at(position, deposit)
			else:
				substrate.add_at(position, deposit)
			# Document clamped-away nutrient as an explicit loss when deposit < value.
			var clamped_away: float = maxf(0.0, nutrient_value - deposit)
			if clamped_away > 0.001 and meal_chain_id > 0:
				var sim_loss: Variant = w.get("sim") if w != null else null
				if sim_loss != null and sim_loss.has_method("trace_food_web"):
					sim_loss.trace_food_web(meal_chain_id, "documented_loss",
						clamped_away, "substrate_cap")
			if randf() < 0.17 and w != null and w.has_method("add_mulm_voxel"):
				w.add_mulm_voxel(global_position)
			if w != null and w.has_method("spawn_substrate_dust"):
				w.spawn_substrate_dust(global_position)
	else:
		_settle_timer += dt
		var floor_flow := Vector3.ZERO
		if w != null and w.has_method("sample_flow"):
			floor_flow = w.sample_flow(global_position)
		floor_drift_step(dt, Vector2(floor_flow.x, floor_flow.z))
		if w != null and w.has_method("clamp_xyz_in_tank"):
			global_position = w.clamp_xyz_in_tank(global_position, 0.18, voxel_size * 0.5)
		if kind == KIND_FOOD and food_subtype == FOOD_SUB_WAFER:
			var graze_bite: float = _wafer_graze_bite(sim_n, w, dt)
			if graze_bite > 0.0 and rasp_wafer(graze_bite):
				return true
		_interp_to = position
		_push_visual()
		if _settle_timer > 4.0:
			return true
		_try_fish_stir_lift(w, dt)
		return false
	if w != null and w.has_method("clamp_xyz_in_tank"):
		global_position = w.clamp_xyz_in_tank(global_position, 0.18, voxel_size * 0.5)
	_interp_to = position
	_push_visual()
	return false


func _process(_dt: float) -> void:
	var world_n: Node = _resolve_world()
	var sim_n: Variant = world_n.get("sim") if world_n != null else null
	if sim_n == null or not sim_n.has_method("sim_tick_blend"):
		return
	if sim_n.has_method("is_creature_visible_to_camera"):
		var vis: bool = sim_n.is_creature_visible_to_camera(self)
		if vis != _was_camera_visible:
			_interp_from = _interp_to
		_was_camera_visible = vis
	var blend: float = sim_n.sim_tick_blend()
	position = _interp_from.lerp(_interp_to, blend)
	_push_visual()


func _try_fish_stir_lift(w: Node, dt: float) -> void:
	if w == null or settled:
		return
	var sim_n: Variant = w.get("sim")
	if sim_n == null:
		return
	var fish_arr: Variant = sim_n.get("fish")
	if not (fish_arr is Array):
		return
	for f_v in fish_arr as Array:
		if f_v == null or not is_instance_valid(f_v):
			continue
		var fp: Vector3 = f_v.position as Vector3
		if Vector2(fp.x - position.x, fp.z - position.z).length_squared() > 0.42:
			continue
		var spd: float = float(f_v.get("speed") if f_v.get("speed") != null else 0.0)
		if spd < 0.28:
			continue
		settled = false
		_settle_timer = 0.0
		position.y += dt * lerpf(0.08, 0.22, clampf(spd, 0.0, 1.0))
		break


func _reset_motion_interp() -> void:
	_interp_from = position
	_interp_to = position


func _visual_pos() -> Vector3:
	# MultiMesh instances share waste_root space with particle nodes.
	return position


func _food_surface_y(w: Node) -> float:
	if w != null and w.get("WATER_HEIGHT") != null:
		return float(w.WATER_HEIGHT) - 0.025
	return substrate_top_y + 4.5


func _orphan_batch_slot() -> void:
	_batch_slot = WasteParticleBatch.SLOT_NONE


func _hide_fallback_mesh() -> void:
	if _fallback_mesh != null and is_instance_valid(_fallback_mesh):
		_fallback_mesh.visible = false


func _spawn_pellet_bubbles() -> void:
	var puff := GPUParticles3D.new()
	puff.amount = 3
	puff.lifetime = 0.7
	puff.one_shot = true
	puff.position = global_position
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.4
	pm.gravity = Vector3(0, 0.2, 0)
	pm.spread = 12.0
	puff.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.01
	mesh.height = 0.02
	mesh.radial_segments = 4
	mesh.rings = 1
	mesh.material = VoxelMat.make_bubble(Color(0.9, 0.96, 1.0, 0.4))
	puff.draw_pass_1 = mesh
	var host: Node = _resolve_world()
	if host == null:
		return
	host.add_child(puff)
	puff.emitting = true
	if is_inside_tree():
		get_tree().create_timer(0.8).timeout.connect(puff.queue_free)


# VISUAL_TRUTH #328 — wafer rim decays in XZ; Y thickness stays flat.
func rasp_wafer(amount: float) -> bool:
	if kind != KIND_FOOD or food_subtype != FOOD_SUB_WAFER:
		return true
	nutrient_value = maxf(0.0, nutrient_value - amount)
	var spent: float = 1.0 - clampf(
		nutrient_value / maxf(_wafer_start_nv, 0.05), 0.0, 1.0)
	_wafer_radius_frac = maxf(WAFER_MIN_RADIUS_FRAC, 1.0 - spent * 0.84)
	_push_visual()
	return nutrient_value <= 0.04


func _wafer_graze_bite(sim_n: Variant, _w: Node, dt: float) -> float:
	var pull: float = 0.0
	if sim_n != null and sim_n.has_method("feeders_near"):
		pull = maxf(pull, float(sim_n.feeders_near(global_position, 0.52)))
	if sim_n != null and sim_n.get("shrimp") != null:
		var shrimp_arr: Variant = sim_n.get("shrimp")
		if shrimp_arr is Array:
			for sh_v in shrimp_arr as Array:
				if sh_v == null or not is_instance_valid(sh_v):
					continue
				var d2: float = (sh_v as Node3D).global_position.distance_squared_to(global_position)
				if d2 < 0.22 * 0.22:
					pull = maxf(pull, 1.0 - sqrt(d2) / 0.22)
	if pull < 0.18:
		return 0.0
	return pull * dt * 0.85


func _worm_wriggle_phase() -> float:
	var rate: float = 2.1 if food_subtype == FOOD_SUB_BLOODWORM else 3.4
	return sin(_life * rate + position.x * 4.7 + position.z * 3.9)


func _worm_wriggle_offset(dt: float) -> Vector3:
	if food_subtype != FOOD_SUB_WORM and food_subtype != FOOD_SUB_BLOODWORM:
		return Vector3.ZERO
	var phase: float = _worm_wriggle_phase()
	var amp: float = 0.018 if food_subtype == FOOD_SUB_BLOODWORM else 0.012
	return Vector3(
		sin(phase * 1.7) * amp,
		cos(phase) * amp * 0.35,
		sin(phase * 0.85 + 1.2) * amp * 0.65) * maxf(dt, 0.001) * 30.0


func _clear_worm_segments() -> void:
	for seg in _worm_segments:
		if seg != null and is_instance_valid(seg):
			seg.queue_free()
	_worm_segments.clear()


func _clear_stringy_segments() -> void:
	for seg in _stringy_segments:
		if seg != null and is_instance_valid(seg):
			seg.queue_free()
	_stringy_segments.clear()


func _sync_stringy_visual() -> void:
	var reduced: bool = AccessibilityRuntime.reduced_motion_enabled()
	var trail: Vector3 = stringy_trail_scale(reduced)
	var seg_n: int = 2 if trail.z < 2.2 else 3
	var s: float = maxf(voxel_size, 0.06)
	while _stringy_segments.size() < seg_n:
		var seg := MeshInstance3D.new()
		seg.name = "StringySeg%d" % _stringy_segments.size()
		seg.mesh = VoxelMat.get_box(Vector3.ONE)
		var seg_mat: ShaderMaterial = VoxelMat.make_voxel_mm().duplicate() as ShaderMaterial
		seg_mat.set_shader_parameter("albedo", _vis_color)
		seg.material_override = seg_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(seg)
		_stringy_segments.append(seg)
	while _stringy_segments.size() > seg_n:
		var extra: MeshInstance3D = _stringy_segments.pop_back()
		if extra != null and is_instance_valid(extra):
			extra.queue_free()
	var unit_len: float = s * 0.82
	for i in seg_n:
		var seg: MeshInstance3D = _stringy_segments[i]
		if seg == null or not is_instance_valid(seg):
			continue
		seg.visible = true
		var taper: float = 1.0 - float(i) * 0.11
		seg.scale = Vector3(trail.x * s * taper, trail.y * s * taper, trail.z * unit_len / float(seg_n))
		seg.position = Vector3(0.0, 0.0, -unit_len * 0.45 + float(i) * unit_len * 0.92)
		if seg.material_override is ShaderMaterial:
			(seg.material_override as ShaderMaterial).set_shader_parameter("albedo", _vis_color)


func _apply_food_expire_visual() -> void:
	_sync_fallback_mesh()
	if _fallback_mesh == null or not is_instance_valid(_fallback_mesh):
		return
	if _food_fade <= 0.0:
		return
	var mat_v: Variant = _fallback_mesh.material_override
	if mat_v is ShaderMaterial:
		var faded: Color = _food_display_color()
		faded.a = lerpf(_vis_color.a, 0.12, _food_fade)
		(mat_v as ShaderMaterial).set_shader_parameter("albedo", faded)
	_fallback_mesh.scale *= lerpf(1.0, 0.55, _food_fade)


func _sync_fallback_mesh() -> void:
	if kind != KIND_FOOD:
		_hide_fallback_mesh()
		_clear_worm_segments()
		return
	if food_subtype == FOOD_SUB_BLOODWORM or food_subtype == FOOD_SUB_WORM:
		_hide_fallback_mesh()
		_sync_worm_chain_visual()
		return
	_clear_worm_segments()
	if _fallback_mesh == null:
		_fallback_mesh = MeshInstance3D.new()
		_fallback_mesh.name = "FoodFallback"
		_fallback_mesh.mesh = VoxelMat.get_box(Vector3.ONE)
		var food_mat: ShaderMaterial = VoxelMat.make_voxel_mm().duplicate() as ShaderMaterial
		food_mat.set_shader_parameter("albedo", _vis_color)
		_fallback_mesh.material_override = food_mat
		_fallback_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_fallback_mesh)
	_fallback_mesh.visible = true
	var s: float = maxf(voxel_size, 0.08)
	var shape := Vector3(s, s, s)
	if kind == KIND_FOOD:
		match food_subtype:
			FOOD_SUB_FLAKE:
				shape = Vector3(s * 1.85, s * 0.18, s * 1.35)
				var flake_yaw: float = fmod(position.x * 17.3 + position.z * 11.9 + 0.37, TAU)
				_fallback_mesh.rotation = Vector3(
					sin(_life * 3.4) * 1.1 if not AccessibilityRuntime.reduced_motion_enabled() else 0.0,
					flake_yaw,
					sin(_life * 2.7 + flake_yaw) * 0.22 if not AccessibilityRuntime.reduced_motion_enabled() else 0.0)
			FOOD_SUB_WAFER:
				shape = Vector3(s * 1.6 * _wafer_radius_frac, s * 0.28, s * 1.6 * _wafer_radius_frac)
				if settled:
					_fallback_mesh.rotation = Vector3.ZERO
			_:
				shape = Vector3(s * 0.7, s * 0.7, s * 0.7)
	_fallback_mesh.scale = shape
	var draw_col: Color = _food_display_color()
	if _fallback_mesh.material_override is ShaderMaterial:
		(_fallback_mesh.material_override as ShaderMaterial).set_shader_parameter("albedo", draw_col)
	if mold_whisker_factor() > 0.08 and not AccessibilityRuntime.reduced_motion_enabled():
		var halo_s: float = s * lerpf(1.12, 1.38, mold_whisker_factor())
		_fallback_mesh.scale = shape * Vector3(halo_s / maxf(shape.x, 0.001), 1.0, halo_s / maxf(shape.z, 0.001))


func _sync_worm_chain_visual() -> void:
	var seg_n: int = 3 if food_subtype == FOOD_SUB_BLOODWORM else 2
	var s: float = maxf(voxel_size, 0.08)
	while _worm_segments.size() < seg_n:
		var seg := MeshInstance3D.new()
		seg.name = "WormSeg%d" % _worm_segments.size()
		seg.mesh = VoxelMat.get_box(Vector3.ONE)
		var seg_mat: ShaderMaterial = VoxelMat.make_voxel_mm().duplicate() as ShaderMaterial
		seg_mat.set_shader_parameter("albedo", _vis_color)
		seg.material_override = seg_mat
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(seg)
		_worm_segments.append(seg)
	while _worm_segments.size() > seg_n:
		var extra: MeshInstance3D = _worm_segments.pop_back()
		if extra != null and is_instance_valid(extra):
			extra.queue_free()
	var phase: float = _worm_wriggle_phase()
	var motion_k: float = 0.0 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
	for i in seg_n:
		var seg: MeshInstance3D = _worm_segments[i]
		if seg == null or not is_instance_valid(seg):
			continue
		seg.visible = true
		var t: float = float(i) / float(maxi(1, seg_n - 1))
		var bulge: float = 1.0 - absf(t - 0.5) * 0.35
		var seg_len: float = s * (0.38 if food_subtype == FOOD_SUB_BLOODWORM else 0.42)
		seg.scale = Vector3(s * 0.32 * bulge, s * 0.30 * bulge, seg_len)
		var wave: float = sin(phase + float(i) * 0.9) * motion_k
		var base_z: float = -s * 0.55 + t * s * 1.1
		seg.position = Vector3(wave * s * 0.22, wave * s * 0.08, base_z)
		seg.rotation = Vector3(wave * 0.35, 0.0, wave * 0.48)
		if seg.material_override is ShaderMaterial:
			(seg.material_override as ShaderMaterial).set_shader_parameter("albedo", _food_display_color())


func _resolve_world() -> Node:
	if _world != null and is_instance_valid(_world):
		return _world
	if is_inside_tree():
		var wr: Node = get_parent()
		if wr != null and wr.get_parent() != null:
			_world = wr.get_parent()
	if _world == null and is_inside_tree():
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			var scene: Node = (ml as SceneTree).current_scene
			if scene != null:
				_world = scene.get_node_or_null("SubViewport/World")
	return _world


func _batch() -> WasteParticleBatch:
	var wr: Node = get_parent()
	if wr != null:
		for c in wr.get_children():
			if c is WasteParticleBatch:
				return c as WasteParticleBatch
	var world_n: Node = _resolve_world()
	if world_n == null:
		return null
	var sim_n: Variant = world_n.get("sim")
	if sim_n == null:
		return null
	var from_sim: Variant = sim_n.get("waste_batch")
	if from_sim is WasteParticleBatch:
		return from_sim as WasteParticleBatch
	return null


func _claim_batch_slot() -> void:
	if _batch_slot >= 0:
		return
	var batch: WasteParticleBatch = _batch()
	if batch == null:
		return
	_batch_slot = batch.claim_slot(self)


func _release_batch_slot() -> void:
	if _batch_slot < 0:
		return
	var batch: WasteParticleBatch = _batch()
	if batch != null:
		batch.release_slot(_batch_slot)
	_batch_slot = WasteParticleBatch.SLOT_NONE


func _push_visual() -> void:
	if kind == KIND_FOOD:
		_sync_fallback_mesh()
		return
	if _stringy_active():
		if _batch_slot >= 0:
			var batch_hide: WasteParticleBatch = _batch()
			if batch_hide != null:
				batch_hide.sync_slot(_batch_slot, _visual_pos(), 0.001, _vis_color, kind, food_subtype)
		_sync_stringy_visual()
		return
	_clear_stringy_segments()
	if _batch_slot < 0:
		return
	var batch: WasteParticleBatch = _batch()
	if batch == null:
		return
	batch.sync_slot(_batch_slot, _visual_pos(), voxel_size, _vis_color, kind, food_subtype)


func has_batch_slot() -> bool:
	return _batch_slot >= 0
