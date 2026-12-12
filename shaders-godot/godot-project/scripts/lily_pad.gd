# Lily pad - radial surface plant.
#
# === Dynamic growth ===
# Now grows incrementally: starts as a small 4-voxel pad that expands over
# time by adding new phyllotaxis-arranged leaf voxels. The stem grows first
# (reaching from substrate to the surface), then the pad expands. Flower
# buds appear once the pad reaches maturity and open into the layered bloom.
# Mature pads can produce runner stems that spawn new pads nearby.
#
# Mathematical structure: Vogel's spiral / sunflower phyllotaxis for the pad
# voxels, with golden angle spacing for maximally even coverage.
#
# === Rhizome unit (PA-B10 / A12 I12.a–b / A42 I42.h) ===
# Nymphaea is a submerged rhizome that issues successive leaf↔flower units;
# petiole length tracks the live water column (aerenchyma ≈ depth). This host
# stays a tethered pad guild — not merged into Plant / FloatingPlant. Motion
# (#1–#10 bob/tilt/ripple) is preserved on PadMotion; rhizome stays
# world-anchored under the substrate while the lamina bobs.

extends Node3D
class_name LilyPad

const VOXEL_SIZE: float = 0.18
const PETIOLE_REBUILD_EPS: float = 0.08
const COLUMN_SYNC_INTERVAL_S: float = 1.25

@export var pad_radius: float = 0.95
@export var pad_voxels: int = 28
## World Y of the rhizome crown (legacy save key `stem_y`).
@export var stem_y: float = 1.6

var _t: float = 0.0
var _phase: float = 0.0
var pad_top: Color = Color8(90, 145, 70)
var pad_bot: Color = Color8(45, 90, 50)
var has_flower: bool = false

# ---- Rhizome unit / depth-matched petiole ----
var rhizome_y: float = 1.6
var water_surface_y: float = 6.5
## Cached `water_surface_y - rhizome_y` (petiole span through the column).
var petiole_len: float = 0.0
## Sympodial unit index (foundation for multi-lamina / leaf↔flower phases).
var _unit_index: int = 0
enum UnitPhase { LEAF, FLOWER }
var _unit_phase: int = UnitPhase.LEAF

# ---- Dynamic growth state ----
var _current_pad_voxels: int = 0
var _growth_timer: float = 0.0
var _growth_interval: float = 3.0
var _stem_built: bool = false
var _pad_voxel_nodes: Array[MeshInstance3D] = []
var _pad_voxel_meta: Array[Dictionary] = []
enum FlowerStage { NONE, BUD, OPENING, FULL, FADING }
var _flower_stage: int = FlowerStage.NONE
var _flower_timer: float = 0.0
var _flower_open_frac: float = 0.0
var _flower_nodes: Array[MeshInstance3D] = []
var _runner_timer: float = 0.0
var _has_run: bool = false

# ---- Motion state (#1–#10) ----
var _base_y: float = 0.0
var _spin_rate: float = 0.0
var _tilt: Vector2 = Vector2.ZERO
var _ripple_rock: float = 0.0
var _pad_offset: Vector3 = Vector3.ZERO
var _stem_node: MeshInstance3D = null
var _pad_motion: Node3D = null
var _flower_holder: Node3D = null
var _rhizome_node: Node3D = null
var _petiole_holder: Node3D = null
var _petiole_segs: Array[MeshInstance3D] = []
var _age_s: float = 0.0
var _shed_timer: float = 0.0
var _column_sync_t: float = 0.0

const GOLDEN_ANGLE: float = 2.39996322972865332


func init_at(world_pos: Vector3, base_y: float) -> void:
	# Prefer global when parented (world spawn); fall back to local for
	# headless smokes that call init the same frame as add_child.
	if is_inside_tree():
		global_position = world_pos
	else:
		position = world_pos
	_base_y = world_pos.y
	stem_y = base_y
	rhizome_y = base_y
	water_surface_y = world_pos.y
	_phase = randf() * TAU
	_spin_rate = randf_range(-0.025, 0.025)
	_unit_index = 0
	_unit_phase = UnitPhase.LEAF
	if _pad_motion == null:
		_pad_motion = Node3D.new()
		_pad_motion.name = "PadMotion"
		add_child(_pad_motion)
	if _flower_holder == null:
		_flower_holder = Node3D.new()
		_flower_holder.name = "FlowerHolder"
		_pad_motion.add_child(_flower_holder)
	_ensure_structure_holders()
	_sync_column_depth(water_surface_y, rhizome_y, true)
	for i in 4:
		_add_pad_voxel()


## Live water-column sync (I12.b / I42.h). Rebuilds the petiole when depth
## changes by more than PETIOLE_REBUILD_EPS. Keeps PadMotion bob/tilt intact.
func sync_column_depth(water_y: float, substrate_or_rhizome_y: float) -> void:
	_sync_column_depth(water_y, substrate_or_rhizome_y, false)


func petiole_length() -> float:
	return petiole_len


func rhizome_world_position() -> Vector3:
	return Vector3(position.x, rhizome_y, position.z)


func unit_index() -> int:
	return _unit_index


func unit_phase() -> int:
	return _unit_phase


func _ensure_structure_holders() -> void:
	if _petiole_holder == null or not is_instance_valid(_petiole_holder):
		_petiole_holder = Node3D.new()
		_petiole_holder.name = "Petiole"
		add_child(_petiole_holder)
	if _rhizome_node == null or not is_instance_valid(_rhizome_node):
		_rhizome_node = Node3D.new()
		_rhizome_node.name = "Rhizome"
		add_child(_rhizome_node)


func _sync_column_depth(water_y: float, rhizome_world_y: float, force: bool) -> void:
	water_surface_y = water_y
	rhizome_y = rhizome_world_y
	stem_y = rhizome_y  # save / spawn compat
	# A12 / A42: petiole_len = water_surface_y − rhizome_y (aerenchyma ≈ depth).
	# Subtract a half-voxel so the top segment meets the lamina underside.
	var new_len: float = maxf(water_surface_y - rhizome_y - VOXEL_SIZE * 0.5, 0.05)
	if not force and absf(new_len - petiole_len) < PETIOLE_REBUILD_EPS:
		_place_rhizome_local()
		return
	petiole_len = new_len
	_build_rhizome()
	_rebuild_petiole()


func _place_rhizome_local() -> void:
	if _rhizome_node == null or not is_instance_valid(_rhizome_node):
		return
	# Cancel pad bob so the rhizome stays world-fixed under the substrate.
	var bob: float = position.y - _base_y
	_rhizome_node.position = Vector3(0.0, rhizome_y - _base_y - bob, 0.0)


func _build_rhizome() -> void:
	_ensure_structure_holders()
	_free_children_now(_rhizome_node)
	# Horizontal monochasial crown under the substrate — foundation for
	# successive leaf↔flower units (I12.c multi-lamina lands later).
	var rhiz_col: Color = Color8(48, 58, 36)
	var tip_col: Color = Color8(62, 74, 44)
	var axis: Vector2 = Vector2(cos(_phase + 0.7), sin(_phase + 0.7))
	var segs: int = 3
	for i in segs:
		var t: float = float(i) / float(maxi(segs - 1, 1))
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var thick: float = VOXEL_SIZE * lerpf(0.55, 0.38, t)
		bm.size = Vector3(thick * 1.35, thick * 0.72, thick)
		mi.mesh = bm
		mi.material_override = _make_mat(rhiz_col.lerp(tip_col, t), 0.02)
		mi.position = Vector3(axis.x * t * 0.42, 0.0, axis.y * t * 0.42)
		mi.rotation.y = atan2(axis.x, axis.y)
		_rhizome_node.add_child(mi)
	_place_rhizome_local()


func _free_children_now(holder: Node) -> void:
	if holder == null or not is_instance_valid(holder):
		return
	var kids: Array = holder.get_children()
	for c in kids:
		holder.remove_child(c)
		c.free()


func _clear_petiole() -> void:
	_stem_node = null
	_petiole_segs.clear()
	_free_children_now(_petiole_holder)


func _rebuild_petiole() -> void:
	_ensure_structure_holders()
	_clear_petiole()
	_stem_built = true
	var stem_h: float = petiole_len
	if stem_h <= 0.0:
		return
	# Organic curved petiole instead of a rigid vertical pole.
	var segs: int = clampi(int(ceilf(stem_h / 0.45)), 5, 10)
	var bow_dir: Vector2 = Vector2(cos(_phase), sin(_phase))
	var bow_amp: float = clampf(stem_h * 0.075, 0.08, 0.32)
	var root_col: Color = Color8(56, 68, 42)
	var top_col: Color = Color8(78, 106, 54)
	var prev_p: Vector3 = Vector3.ZERO
	for s in segs:
		var f0: float = float(s) / float(segs)
		var f1: float = float(s + 1) / float(segs)
		var fm: float = (f0 + f1) * 0.5
		var s_curve0: float = sin(f0 * PI) * bow_amp + sin(f0 * TAU) * bow_amp * 0.22
		var s_curve1: float = sin(f1 * PI) * bow_amp + sin(f1 * TAU) * bow_amp * 0.22
		var p0: Vector3 = Vector3(bow_dir.x * s_curve0, -f0 * stem_h, bow_dir.y * s_curve0)
		var p1: Vector3 = Vector3(bow_dir.x * s_curve1, -f1 * stem_h, bow_dir.y * s_curve1)
		if s > 0:
			p0 = prev_p
		prev_p = p1
		var seg_vec: Vector3 = p1 - p0
		var seg_len: float = seg_vec.length()
		var thick: float = VOXEL_SIZE * lerpf(0.24, 0.30, fm)
		var seg := MeshInstance3D.new()
		var seg_mesh := BoxMesh.new()
		seg_mesh.size = Vector3(thick, seg_len * 1.06, thick)
		seg.mesh = seg_mesh
		seg.material_override = _make_mat(top_col.lerp(root_col, fm), 0.04)
		seg.position = (p0 + p1) * 0.5
		var up_dir: Vector3 = -seg_vec.normalized()
		if absf(up_dir.y) < 0.999:
			var axis: Vector3 = Vector3.UP.cross(up_dir).normalized()
			var ang: float = acos(clampf(Vector3.UP.dot(up_dir), -1.0, 1.0))
			seg.basis = Basis(axis, ang)
		_petiole_holder.add_child(seg)
		_petiole_segs.append(seg)
		if s == 0:
			_stem_node = seg


func _build_stem() -> void:
	# Legacy entry — depth path owns rebuilds.
	_rebuild_petiole()


func _add_pad_voxel() -> void:
	if _current_pad_voxels >= pad_voxels:
		return
	var i: int = _current_pad_voxels
	var t: float = float(i + 1) / float(pad_voxels)
	var r: float = sqrt(t) * pad_radius
	var theta: float = float(i) * GOLDEN_ANGLE
	# Classic lily-pad V-notch (sinus) on outer ring so pads read as botanical leaves.
	var ang_diff: float = absf(wrapf(theta, -PI, PI))
	if t > 0.28 and ang_diff < 0.28:
		_current_pad_voxels += 1
		return
	var x: float = cos(theta) * r
	var z: float = sin(theta) * r
	var is_new: bool = (_current_pad_voxels > pad_voxels * 0.7)
	var top_color: Color = pad_top.lightened(0.1) if is_new else pad_top
	var top := MeshInstance3D.new()
	var top_mesh := BoxMesh.new()
	top_mesh.size = Vector3(VOXEL_SIZE * 1.5, VOXEL_SIZE * 0.45, VOXEL_SIZE * 1.5)
	top.mesh = top_mesh
	top.material_override = _make_mat(top_color, 0.10 if t < 0.55 else 0.07)
	top.position = Vector3(x, 0.0, z)
	_pad_motion.add_child(top)
	_pad_voxel_nodes.append(top)
	_pad_voxel_meta.append({
		"t": t, "phase": randf() * TAU, "base_y": 0.0,
		"is_edge": t > 0.55,
	})
	if t > 0.55:
		var under := MeshInstance3D.new()
		var under_mesh := BoxMesh.new()
		under_mesh.size = Vector3(VOXEL_SIZE * 1.3, VOXEL_SIZE * 0.20, VOXEL_SIZE * 1.3)
		under.mesh = under_mesh
		under.material_override = _make_mat(pad_bot, 0.05)
		under.position = Vector3(x, -VOXEL_SIZE * 0.3, z)
		_pad_motion.add_child(under)
	_current_pad_voxels += 1


func tick(dt: float) -> void:
	_t += dt
	_age_s += dt

	# Surface bob (#1).
	var bob: float = sin(_t * 0.45 + _phase) * 0.014
	position.y = _base_y + bob
	_place_rhizome_local()

	# Depth-matched petiole — rebuild when the live column drifts (I12.b).
	_column_sync_t += dt
	if _column_sync_t >= COLUMN_SYNC_INTERVAL_S:
		_column_sync_t = 0.0
		_maybe_sync_column_from_world()

	# Slow yaw drift (#2).
	rotation.y += dt * _spin_rate

	# Tilt with surface current (#3).
	var drift: Vector3 = _surface_drift_vec()
	if drift.length_squared() > 1e-6:
		var target_tilt := Vector2(drift.x, drift.z) * 0.18
		_tilt = _tilt.lerp(target_tilt, clampf(dt * 0.55, 0.0, 1.0))
	else:
		_tilt = _tilt.lerp(Vector2.ZERO, clampf(dt * 0.4, 0.0, 1.0))
	# Ripple rock from fish (#4) — springs back.
	if _ripple_rock > 1e-5:
		_ripple_rock = lerpf(_ripple_rock, 0.0, clampf(dt * 3.2, 0.0, 1.0))
	var rock: float = sin(_t * 1.35 + _phase) * _ripple_rock
	_pad_motion.rotation.x = _tilt.y * 0.12 + rock
	_pad_motion.rotation.z = -_tilt.x * 0.12 + rock * 0.55

	# Flexible stem — pad drifts laterally off anchor (#6).
	var spring_target: Vector3 = Vector3(_tilt.x * 0.05, 0.0, _tilt.y * 0.05)
	_pad_offset = _pad_offset.lerp(spring_target, clampf(dt * 1.6, 0.0, 1.0))
	_pad_motion.position = _pad_offset

	# Edge undulation (#5) + aging color (#9).
	for vi in _pad_voxel_nodes.size():
		var node: MeshInstance3D = _pad_voxel_nodes[vi]
		if not is_instance_valid(node):
			continue
		var meta: Dictionary = _pad_voxel_meta[vi]
		var edge: bool = bool(meta.get("is_edge", false))
		var wiggle: float = 0.0
		if edge:
			wiggle = sin(_t * 0.72 + float(meta.get("phase", 0.0))) * 0.006
		node.position.y = float(meta.get("base_y", 0.0)) + wiggle
		if _age_s > 90.0:
			var age_frac: float = clampf((_age_s - 90.0) / 240.0, 0.0, 1.0)
			var mat: ShaderMaterial = node.material_override as ShaderMaterial
			if mat != null:
				var aged: Color = pad_top.lerp(Color8(130, 145, 55), age_frac * 0.35)
				if edge:
					aged = aged.lerp(Color8(95, 75, 40), age_frac * 0.25)
				mat.set_shader_parameter("albedo", VoxelMat.boost_foliage_color(aged))

	# Dew / wet sheen on bob (#8).
	var sheen: float = 0.08 + absf(sin(_t * 0.6 + _phase)) * 0.06
	for node in _pad_voxel_nodes:
		if is_instance_valid(node):
			var mat: ShaderMaterial = node.material_override as ShaderMaterial
			if mat != null:
				mat.set_shader_parameter("color_vibrancy", 1.18 + sheen)

	_growth_timer += dt
	if _current_pad_voxels < pad_voxels and _growth_timer >= _growth_interval:
		_growth_timer = 0.0
		_add_pad_voxel()

	if _flower_stage == FlowerStage.NONE \
			and _current_pad_voxels >= int(pad_voxels * 0.7) \
			and randf() < 0.002:
		_begin_flower()
	_tick_flower(dt)

	if _current_pad_voxels >= pad_voxels:
		_runner_timer += dt
		if not _has_run and _runner_timer > 45.0 and randf() < 0.15:
			_has_run = true
			_try_propagate()

	# Occasional edge voxel shed on old pads (#9).
	if _current_pad_voxels > 10 and _age_s > 120.0:
		_shed_timer += dt
		if _shed_timer > 55.0 and randf() < 0.08:
			_shed_timer = 0.0
			_shed_edge_voxel()


func nudge_ripple(intensity: float = 1.0) -> void:
	_ripple_rock = clampf(_ripple_rock + intensity * 0.14, 0.0, 0.22)


func effective_shade_radius() -> float:
	if _current_pad_voxels < int(pad_voxels * 0.45):
		return 0.0
	return pad_radius * clampf(float(_current_pad_voxels) / float(pad_voxels), 0.35, 1.0)


func surface_rest_position() -> Vector3:
	return global_position + _pad_offset


func fry_shade_factor() -> float:
	return clampf(effective_shade_radius() / maxf(pad_radius, 0.01), 0.0, 1.0) * 0.55


func ecology_biomass() -> float:
	var rhiz: float = 1.5 if _rhizome_node != null and is_instance_valid(_rhizome_node) else 0.0
	return float(_current_pad_voxels) + (2.0 if _stem_built else 0.0) + rhiz


func ecology_nutrient_demand() -> float:
	return 0.22


func ecology_graze(amount: int) -> int:
	var removed: int = 0
	for _i in amount:
		var before: int = _current_pad_voxels
		_shed_edge_voxel()
		if _current_pad_voxels >= before:
			break
		removed += 1
	return removed


func ecology_die() -> void:
	queue_free()


func _surface_drift_vec() -> Vector3:
	var n: Node = get_parent()
	while n != null:
		if n.get("surface_drift_vec") != null:
			return n.surface_drift_vec
		n = n.get_parent()
	return Vector3.ZERO


func _shed_edge_voxel() -> void:
	if _pad_voxel_nodes.is_empty():
		return
	var idx: int = _pad_voxel_nodes.size() - 1
	while idx >= 0:
		if bool(_pad_voxel_meta[idx].get("is_edge", false)):
			var node: MeshInstance3D = _pad_voxel_nodes[idx]
			if is_instance_valid(node):
				node.queue_free()
			_pad_voxel_nodes.remove_at(idx)
			_pad_voxel_meta.remove_at(idx)
			_current_pad_voxels = _pad_voxel_nodes.size()
			return
		idx -= 1


func _find_world() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("light_penetration_at"):
			return n
		n = n.get_parent()
	return null


func _begin_flower() -> void:
	_flower_stage = FlowerStage.BUD
	_flower_timer = 0.0
	var bud := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(VOXEL_SIZE * 0.5, VOXEL_SIZE * 0.5, VOXEL_SIZE * 0.5)
	bud.mesh = bm
	bud.material_override = _make_mat(pad_top.darkened(0.1), 0.05)
	bud.position = Vector3(0, VOXEL_SIZE * 0.3, 0)
	_flower_holder.add_child(bud)
	_flower_nodes.append(bud)
	var sim_gate: Node = _find_sim_driver()
	if sim_gate != null and sim_gate.has_method("log_story_event"):
		sim_gate.log_story_event("A lily pad opened its bloom on the surface.")
	if sim_gate != null and sim_gate.has_method("emit_eco_event"):
		sim_gate.emit_eco_event("flora", "Lily pad flowering on the surface.", 1)
	var amb: Node = get_node_or_null("/root/AmbientAudio")
	if amb != null and amb.has_method("play_aquarium_event"):
		amb.play_aquarium_event("story", 0.55)


func _tick_flower(dt: float) -> void:
	if _flower_stage == FlowerStage.NONE:
		return
	_flower_timer += dt
	match _flower_stage:
		FlowerStage.BUD:
			if _flower_timer > 6.0:
				_flower_stage = FlowerStage.OPENING
				_flower_timer = 0.0
				_flower_open_frac = 0.0
				_build_flower_meshes()
		FlowerStage.OPENING:
			_flower_open_frac = clampf(_flower_timer / 5.0, 0.0, 1.0)
			_update_flower(_flower_open_frac)
			if _flower_timer > 5.0:
				_flower_stage = FlowerStage.FULL
				_flower_timer = 0.0
		FlowerStage.FULL:
			# Petal flutter (#10) — oscillate around the open pose, never accumulate.
			var flutter: float = sin(_t * 1.15 + _phase) * 0.011
			var n_petals: int = mini(6, _flower_nodes.size())
			for i in n_petals:
				var fn: Node3D = _flower_nodes[i]
				if not is_instance_valid(fn):
					continue
				var base_z: float = float(fn.get_meta("base_rot_z", 0.0))
				var base_x: float = float(fn.get_meta("base_rot_x", 0.0))
				var wobble: float = flutter * (0.75 + sin(_phase + float(i) * 0.85) * 0.25)
				fn.rotation.z = base_z + wobble
				fn.rotation.x = base_x + wobble * 0.4
			if _flower_timer > 30.0:
				_flower_stage = FlowerStage.FADING
				_flower_timer = 0.0
		FlowerStage.FADING:
			var fade: float = clampf(_flower_timer / 8.0, 0.0, 1.0)
			for fn in _flower_nodes:
				if is_instance_valid(fn):
					fn.scale = Vector3.ONE * (1.0 - fade * 0.4)
			if _flower_timer > 8.0:
				_clear_flower()
				_flower_stage = FlowerStage.NONE


func _build_flower_meshes() -> void:
	_clear_flower()
	var palette: Array[Color] = [
		Color8(248, 214, 222),  # blush outer water-lily petal
		Color8(255, 246, 232),  # ivory inner cupped petal
		Color8(245, 194, 76),   # golden stamen crown
	]
	# Outer ring (6 pointed radial petals) + inner cupped ring (6 upright petals).
	for i in 6:
		var f := MeshInstance3D.new()
		var petal_len: float = VOXEL_SIZE * (1.12 - float(i % 2) * 0.12)
		f.mesh = VoxelMat.get_box(Vector3(petal_len, VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.42))
		f.material_override = _make_flower_mat(palette[0])
		_flower_holder.add_child(f)
		_flower_nodes.append(f)
	for i in 6:
		var inner := MeshInstance3D.new()
		inner.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.78, VOXEL_SIZE * 0.13, VOXEL_SIZE * 0.34))
		inner.material_override = _make_flower_mat(palette[1])
		_flower_holder.add_child(inner)
		_flower_nodes.append(inner)
	var center := MeshInstance3D.new()
	center.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.38, VOXEL_SIZE * 0.28, VOXEL_SIZE * 0.38))
	center.material_override = _make_flower_mat(palette[2])
	center.position = Vector3(0, VOXEL_SIZE * 0.42, 0)
	_flower_holder.add_child(center)
	_flower_nodes.append(center)
	_update_flower(0.0)


func _update_flower(open_frac: float) -> void:
	if _flower_nodes.size() < 12:
		return
	for i in 6:
		var angle: float = float(i) / 6.0 * TAU
		var petal_spread: float = lerpf(0.25, 0.88, open_frac) * VOXEL_SIZE
		var f: Node3D = _flower_nodes[i]
		if is_instance_valid(f):
			f.position = Vector3(
				cos(angle) * petal_spread,
				VOXEL_SIZE * (0.34 + (1.0 - open_frac) * 0.18),
				sin(angle) * petal_spread,
			)
			f.rotation = Vector3(0.0, -angle, lerpf(1.05, 0.22, open_frac))
			f.set_meta("base_rot_z", f.rotation.z)
			f.set_meta("base_rot_x", f.rotation.x)
	for i in 6:
		var angle: float = (float(i) + 0.5) / 6.0 * TAU
		var petal_spread: float = lerpf(0.18, 0.52, open_frac) * VOXEL_SIZE
		var inner: Node3D = _flower_nodes[6 + i]
		if is_instance_valid(inner):
			inner.position = Vector3(
				cos(angle) * petal_spread,
				VOXEL_SIZE * (0.44 + (1.0 - open_frac) * 0.14),
				sin(angle) * petal_spread,
			)
			inner.rotation = Vector3(0.0, -angle, lerpf(1.22, 0.58, open_frac))
			inner.set_meta("base_rot_z", inner.rotation.z)
			inner.set_meta("base_rot_x", inner.rotation.x)


func _clear_flower() -> void:
	for fn in _flower_nodes:
		if is_instance_valid(fn):
			fn.queue_free()
	_flower_nodes.clear()


func _try_propagate() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	var new_pos: Vector3 = global_position
	var found: bool = false
	for _attempt in 6:
		var offset := Vector3(
			randf_range(-2.0, 2.0),
			0.0,
			randf_range(-2.0, 2.0),
		)
		var candidate: Vector3 = global_position + offset
		if _is_inside_tank_xz(candidate.x, candidate.z, 0.6):
			new_pos = candidate
			found = true
			break
	if not found:
		return
	_lay_runner_trail(global_position, new_pos, parent_node)
	var new_pad := LilyPad.new()
	parent_node.add_child(new_pad)
	new_pad.pad_radius = pad_radius * randf_range(0.75, 1.0)
	new_pad.pad_voxels = maxi(12, int(pad_voxels * randf_range(0.6, 0.9)))
	new_pad.init_at(new_pos, rhizome_y)


func _maybe_sync_column_from_world() -> void:
	var w: Node = _find_world()
	if w == null:
		return
	var water_y: float = water_surface_y
	var sub_y: float = rhizome_y
	if w.get("WATER_HEIGHT") != null:
		water_y = float(w.get("WATER_HEIGHT"))
	if w.get("SUBSTRATE_DEPTH") != null:
		# Rhizome sits just under the substrate surface.
		sub_y = float(w.get("SUBSTRATE_DEPTH")) - 0.06
	# Keep the lamina rest on the waterline when fill changes.
	if absf(water_y - _base_y) > 0.2:
		_base_y = water_y - 0.1
	_sync_column_depth(water_y, sub_y, false)


func _lay_runner_trail(a: Vector3, b: Vector3, parent_node: Node) -> void:
	var segs: int = clampi(int(round((b - a).length() / 0.4)), 4, 8)
	var runner_color := Color8(60, 90, 45)
	for i in segs:
		var t: float = float(i + 1) / float(segs + 1)
		var p: Vector3 = a.lerp(b, t)
		p.y = a.y - 0.02
		p.x += sin(t * PI * 1.5) * 0.06
		p.z += cos(t * PI * 1.3) * 0.06
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.12, 0.05, 0.12)
		mi.mesh = bm
		mi.material_override = VoxelMat.make_foliage(runner_color)
		mi.position = p
		parent_node.add_child(mi)


func _is_inside_tank_xz(x: float, z: float, margin: float) -> bool:
	var n: Node = get_parent()
	while n != null:
		if n.has_method("_is_inside_tank"):
			return n._is_inside_tank(x, z, margin)
		n = n.get_parent()
	return true


func _make_flower_mat(c: Color) -> Material:
	return VoxelMat.make_flower_foliage(c)


func _make_mat(c: Color, sway: float = 0.08) -> Material:
	var m: ShaderMaterial = VoxelMat.make_foliage(c).duplicate() as ShaderMaterial
	m.set_shader_parameter("sway_amplitude", sway)
	m.set_shader_parameter("sway_speed", 0.9 + randf() * 0.4)
	m.set_shader_parameter("flutter_amplitude", sway * 0.35)
	return m


func _find_sim_driver() -> Node:
	var p: Node = get_parent()
	while p != null:
		var s: Node = p.get_node_or_null("SimDriver")
		if s != null:
			return s
		p = p.get_parent()
	return null
