# An algae patch. Stochastically appears when nutrients are high + plant
# biomass is low (N:P imbalance), spreads slowly, dies off when conditions
# normalize. Now visually dynamic: grows from a single voxel into a small
# cluster during its life, drifts gently with a sin curve, fades alpha
# during senescence. Algae sit just above the substrate where real algae
# would form a biofilm AND where algae-grazer corydoras can reach them.

extends Node3D
class_name Algae

const MAX_LIFE: float = 90.0
const VOXEL_SIZE: float = 0.12

# Distinct algae morphologies. Same lifetime + sim behavior, but each
# type lays out its voxels differently and lives in a different niche so
# the tank reads as a real ecosystem with multiple algae species rather
# than identical green blobs.
#   CLUSTER  — classic biofilm clump, scattered cluster of small cubes (default)
#   SURFACE  — flat scum on the water surface, single wide thin sheet
#   HAIR     — tall filamentous strands attached near a rock or driftwood
#   GSA      — green-spot algae, tiny tightly-packed dots on the tank glass
#   GDA      — green dust algae, micro fuzz spread across glass at higher density
#   BBA      — black beard algae, dark fine filaments on slow-growers + filter outlets
#   DIATOM   — brown diatoms, dull tan sheet on substrate + glass in new tanks
#   CYANO    — blue-green sheet, distinct teal color, the "smelly mat" indicator
enum AlgaeKind { CLUSTER, SURFACE, HAIR, GSA, GDA, BBA, DIATOM, CYANO }

# Up to 5 voxels make up the cluster; new ones appear at growth milestones.
# Each voxel is a per-instance entry in a per-cluster MultiMesh batch — one
# draw call for the whole cluster instead of one per voxel. The Handle
# carries the API the old MeshInstance3D path used (hide on nibble; color
# read for shading) so the rest of the file barely changes.
var _voxels: Array[VoxelBatch.Handle] = []
var _batch: VoxelBatch = null
var _age: float = 0.0
var _phase: float = 0.0
var _shimmer_t: float = 0.0
var _clamp_world: Node = null
var _color: Color = Color8(120, 165, 60)
var _graze_pressure: float = 0.0
var _kind: int = AlgaeKind.CLUSTER


func algae_kind() -> int:
	return _kind


func _kind_color(kind: int, fallback: Color) -> Color:
	match kind:
		AlgaeKind.CLUSTER:
			return Color8(96, 168, 72)
		AlgaeKind.SURFACE:
			return Color8(70, 150, 58)
		AlgaeKind.HAIR:
			return Color8(54, 130, 48)
		AlgaeKind.GSA:
			return Color8(18, 52, 22)
		AlgaeKind.GDA:
			return Color8(150, 176, 96)
		AlgaeKind.BBA:
			return Color8(28, 28, 30)
		AlgaeKind.DIATOM:
			return Color8(150, 112, 68)
		AlgaeKind.CYANO:
			return Color8(36, 150, 140)
		_:
			return fallback


func init(color: Color = Color8(120, 165, 60), kind: int = AlgaeKind.CLUSTER) -> void:
	_kind = kind
	_color = _kind_color(kind, color)
	_phase = randf() * TAU
	# Surface scum is born as a wide thin sheet, hair as a thin vertical
	# strand, GSA as a single tiny dot; the cluster grows the normal way.
	match _kind:
		AlgaeKind.SURFACE:
			_add_voxel(Vector3.ZERO, 1.6, Vector3(2.8, 0.08, 2.8))
		AlgaeKind.HAIR:
			_add_voxel(Vector3.ZERO, 1.0, Vector3(0.12, 2.4, 0.12))
		AlgaeKind.GSA:
			_add_voxel(Vector3.ZERO, 0.35)
		AlgaeKind.GDA:
			# Green dust algae: tiny micro-flecks spread across a wider patch.
			# Initial size: a thin disc of fuzz, ~3-4 specks.
			_add_voxel(Vector3.ZERO, 0.5)
			for i in 3:
				var a: float = randf() * TAU
				var r: float = randf_range(0.10, 0.20)
				_add_voxel(Vector3(cos(a) * r, 0.0, sin(a) * r), 0.42)
		AlgaeKind.BBA:
			_add_voxel(Vector3.ZERO, 0.7, Vector3(0.14, 0.55, 0.14))
			_add_voxel(Vector3(0.04, 0.02, 0.0), 0.55, Vector3(0.1, 0.4, 0.1))
		AlgaeKind.DIATOM:
			# Brown diatoms: a soft tan mat patch. Wider + flatter than GSA.
			_add_voxel(Vector3.ZERO, 1.2, Vector3(1.8, 0.10, 1.8))
		AlgaeKind.CYANO:
			_add_voxel(Vector3.ZERO, 1.4, Vector3(2.2, 0.12, 2.2))
			_add_voxel(Vector3(0.08, 0.04, 0.05), 0.4, Vector3(0.2, 0.2, 0.2))
		_:
			_add_voxel(Vector3.ZERO, 1.0)
	if _kind == AlgaeKind.CYANO and _voxels.size() > 1:
		var bubble: VoxelBatch.Handle = _voxels[_voxels.size() - 1]
		if bubble != null:
			bubble.set_color(Color(0.86, 0.93, 0.9))


# ---- Save / load ----

func to_save_dict() -> Dictionary:
	var voxels_out: Array = []
	for h in _voxels:
		if h == null:
			continue
		voxels_out.append(SaveHelpers.vec3_to_array(h.local_pos))
	return {
		"pos": SaveHelpers.vec3_to_array(global_position),
		"color": SaveHelpers.color_to_array(_color),
		"age": _age,
		"phase": _phase,
		"voxel_count": _voxels.size(),
		"voxels": voxels_out,
		"kind": _kind,
	}


func apply_save_dict(d: Dictionary) -> void:
	_clear_voxels()
	_color = SaveHelpers.array_to_color(d.get("color", []), _color)
	_kind = int(d.get("kind", AlgaeKind.CLUSTER))
	_age = float(d.get("age", 0.0))
	_phase = float(d.get("phase", randf() * TAU))
	var saved_voxels: Variant = d.get("voxels", [])
	if saved_voxels is Array and not (saved_voxels as Array).is_empty():
		for v in saved_voxels:
			var lp: Vector3 = SaveHelpers.array_to_vec3(v, Vector3.ZERO)
			_add_voxel(lp, randf_range(0.55, 1.0))
	else:
		init(_color, _kind)
		var target_count: int = int(d.get("voxel_count", 1))
		while _voxels.size() < target_count:
			_add_voxel(Vector3(randf_range(-0.2, 0.2), randf_range(-0.1, 0.1),
				randf_range(-0.2, 0.2)), randf_range(0.6, 1.0))


func _clear_voxels() -> void:
	for h in _voxels:
		if h != null and h.alive:
			h.hide()
	_voxels.clear()
	if _batch != null and is_instance_valid(_batch.mmi):
		_batch.mmi.queue_free()
	_batch = null


# Called by SimDriver each tick. Returns true if the algae should die off.
func register_grazing(intensity: float) -> void:
	_graze_pressure = clampf(_graze_pressure + intensity, 0.0, 3.0)


func tick(dt: float, conditions_favor: bool) -> bool:
	_graze_pressure = maxf(0.0, _graze_pressure - dt * 0.08)
	# SENTIENCE_THE_SPARK B29 — net grazing pressure couples growth to herbivory.
	var growth_rate: float = 1.0 if conditions_favor else 1.5
	growth_rate *= 1.0 - clampf(_graze_pressure * 0.22, 0.0, 0.8)
	if conditions_favor:
		_age += dt * growth_rate
	else:
		_age += dt * growth_rate * 1.5
	if _graze_pressure > 0.12:
		_age = maxf(0.0, _age - dt * _graze_pressure * 0.35)
		if _graze_pressure > 0.4 and not _voxels.is_empty():
			var cleared: VoxelBatch.Handle = _voxels[0]
			if cleared != null and cleared.alive:
				cleared.set_color(Color(0.74, 0.72, 0.64))
	_phase += dt
	var flow_s: float = 0.0
	var w: Node = get_parent()
	if w != null and w.has_method("flow_strength_at"):
		flow_s = w.flow_strength_at(global_position)
	match _kind:
		AlgaeKind.SURFACE:
			# Hardly moves — just a soft bob.
			position.y += sin(_phase * 0.8) * 0.0008
		AlgaeKind.HAIR:
			rotation.z = sin(_phase * 1.2 + flow_s * 2.0) * (0.22 + flow_s * 0.08)
			rotation.x = cos(_phase * 0.9) * (0.10 + flow_s * 0.05)
		AlgaeKind.GSA:
			pass  # GSA dots stick rigidly to glass
		AlgaeKind.GDA:
			pass  # GDA micro-flecks stick to glass
		_:
			rotation.y = sin(_phase * 0.6) * 0.18
	# Slow undulating brightness wave — throttled to 10 Hz to avoid per-voxel
	# GPU color uploads every sim tick during blooms.
	_shimmer_t += dt
	if _shimmer_t >= 0.1 and (_kind == AlgaeKind.CLUSTER or _kind == AlgaeKind.SURFACE):
		_shimmer_t = 0.0
		for i in _voxels.size():
			var h: VoxelBatch.Handle = _voxels[i]
			if h == null or not h.alive:
				continue
			var wave: float = 0.5 + 0.5 * sin(_phase * 0.85 + float(i) * 0.85)
			var lit: Color = h.base_color.lerp(h.base_color.lightened(0.30), wave)
			h.set_color(lit)
	# Growth milestones differ per kind: cluster spreads in 3D, surface
	# scum widens, hair gets taller, GSA spreads as a clump of dots.
	var life_frac: float = _age / MAX_LIFE
	match _kind:
		AlgaeKind.SURFACE:
			if _voxels.size() < 2 and life_frac > 0.35:
				_add_voxel(Vector3(VOXEL_SIZE * 2.0, 0, 0), 1.4,
					Vector3(2.0, 0.16, 2.0))
			if _voxels.size() < 3 and life_frac > 0.6:
				_add_voxel(Vector3(-VOXEL_SIZE * 1.4, 0, VOXEL_SIZE * 1.6), 1.2,
					Vector3(1.8, 0.14, 1.8))
		AlgaeKind.HAIR:
			if _voxels.size() < 2 and life_frac > 0.25:
				_add_voxel(Vector3(0, VOXEL_SIZE * 1.1, 0), 1.0,
					Vector3(0.22, 1.4, 0.22))
			if _voxels.size() < 3 and life_frac > 0.55:
				_add_voxel(Vector3(VOXEL_SIZE * 0.3, VOXEL_SIZE * 0.5, 0), 0.85,
					Vector3(0.20, 1.0, 0.20))
			if _voxels.size() < 4 and life_frac > 0.8:
				_add_voxel(Vector3(-VOXEL_SIZE * 0.3, VOXEL_SIZE * 1.7, 0), 0.7,
					Vector3(0.18, 0.7, 0.18))
		AlgaeKind.GSA:
			if _voxels.size() < 3 and life_frac > 0.25:
				_add_voxel(Vector3(VOXEL_SIZE * 0.5, 0, 0), 0.6)
			if _voxels.size() < 6 and life_frac > 0.45:
				_add_voxel(Vector3(0, VOXEL_SIZE * 0.5, 0), 0.55)
			if _voxels.size() < 10 and life_frac > 0.7:
				_add_voxel(Vector3(randf_range(-0.4, 0.4) * VOXEL_SIZE,
					randf_range(-0.3, 0.3) * VOXEL_SIZE, 0), 0.45)
		AlgaeKind.GDA:
			# Green dust — dense micro-fleck spread across the glass patch.
			if _voxels.size() < 6 and life_frac > 0.18:
				var a0: float = randf() * TAU
				var r0: float = randf_range(0.08, 0.22)
				_add_voxel(Vector3(cos(a0) * r0, randf_range(-0.06, 0.06), sin(a0) * r0), 0.38)
			if _voxels.size() < 12 and life_frac > 0.38:
				for _i in 2:
					var a1: float = randf() * TAU
					var r1: float = randf_range(0.12, 0.28)
					_add_voxel(Vector3(cos(a1) * r1, randf_range(-0.08, 0.08), sin(a1) * r1), 0.34)
			if _voxels.size() < 18 and life_frac > 0.62:
				_add_voxel(Vector3(randf_range(-0.32, 0.32), randf_range(-0.12, 0.12),
					randf_range(-0.32, 0.32)), 0.30)
		_:
			if _voxels.size() < 2 and life_frac > 0.25:
				_add_voxel(Vector3(VOXEL_SIZE * 0.9, 0, 0), 0.9)
			if _voxels.size() < 3 and life_frac > 0.5:
				_add_voxel(Vector3(-VOXEL_SIZE * 0.7, VOXEL_SIZE * 0.6, VOXEL_SIZE * 0.4), 0.8)
			if _voxels.size() < 4 and life_frac > 0.7:
				_add_voxel(Vector3(VOXEL_SIZE * 0.4, VOXEL_SIZE * 0.9, -VOXEL_SIZE * 0.6), 0.7)
			if _voxels.size() < 5 and life_frac > 0.85:
				_add_voxel(Vector3(0, VOXEL_SIZE * 1.4, 0), 0.6)
	var clamp_w: Node = _clamp_world_node()
	if clamp_w != null:
		global_position = SimGate.clamp_xyz_in_tank(clamp_w, global_position, 0.22, VOXEL_SIZE * 2.0)
	# Senescence fade: in the last 15 % of life, scale shrinks slightly so
	# the cluster visibly retreats before disappearing.
	if life_frac > 0.85:
		var fade_t: float = clampf((1.0 - life_frac) / 0.15, 0.0, 1.0)
		scale = Vector3.ONE * (0.65 + 0.35 * fade_t)
	return _age >= MAX_LIFE


func _clamp_world_node() -> Node:
	if _clamp_world != null and is_instance_valid(_clamp_world):
		return _clamp_world
	var p: Node = get_parent()
	while p != null:
		if p.is_in_group("world") or p.name == "World" or p.has_method("is_inside_tank_volume"):
			_clamp_world = p
			return p
		p = p.get_parent()
	return null


func _add_voxel(local_pos: Vector3, scale_factor: float,
		shape_scale: Vector3 = Vector3.ONE) -> void:
	if _batch == null:
		# One MultiMesh per algae cluster — its parent is this Algae Node3D,
		# so when tick() rotates this node the whole batch rotates with it.
		# Capacity 8 covers every kind's max voxel count (HAIR=4, GSA=10,
		# others ≤5); the batch auto-grows if needed.
		_batch = VoxelBatch.new(self, VoxelMat.make_voxel_mm(), 8)
	# shape_scale lets each algae kind pick a non-cube voxel: flat sheet
	# (surface scum), thin column (hair), tiny dot (GSA). Defaults to a
	# uniform cube for the classic cluster. The size is baked into the
	# per-instance basis scale instead of a unique BoxMesh per voxel.
	var size: Vector3 = Vector3(
		VOXEL_SIZE * scale_factor * shape_scale.x,
		VOXEL_SIZE * scale_factor * shape_scale.y,
		VOXEL_SIZE * scale_factor * shape_scale.z)
	var xform := Transform3D(Basis().scaled(size), local_pos)
	# Slight per-voxel color variation so the cluster reads as organic
	# rather than monolithic. boost_life_color matches the saturation +
	# value lift the old make_fauna() path applied via its color_vibrancy
	# shader uniform — bake it into the per-instance color now that
	# voxel_mm.gdshader reads COLOR directly.
	var shade: float = randf_range(-0.08, 0.08)
	var voxel_color: Color = Color(
		clampf(_color.r + shade, 0.0, 1.0),
		clampf(_color.g + shade, 0.0, 1.0),
		clampf(_color.b + shade, 0.0, 1.0),
	)
	var boosted: Color = VoxelMat.boost_life_color(voxel_color)
	_voxels.append(_batch.add(xform, boosted))
	_batch.flush()


func biomass() -> int:
	return _voxels.size()


func voxel_count() -> int:
	return _voxels.size()


func nibble(amount: int) -> int:
	var taken: int = 0
	for i in amount:
		if _voxels.is_empty():
			break
		var h: VoxelBatch.Handle = _voxels.pop_back()
		if h != null and h.alive:
			h.hide()
		taken += 1
	if _voxels.is_empty():
		_age = MAX_LIFE # mark for death
	return taken
