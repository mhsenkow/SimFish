# Cattail / reed - tall vertical stalk with a distinctive cylindrical
# seed head near the top.
#
# === Dynamic growth ===
# Grows incrementally over time. The stalk extends voxel-by-voxel upward;
# the seed head appears once the stalk tip clears the water surface. Leaf
# blades sprout at growth milestones. At maturity the seed head puffs —
# fluff motes leave via world.begin_cattail_puff while a dried spike remains
# (NATURALISM #551 / PA-B10 / Packet 14 I14.3).
#
# === Waterline hinge (NATURALISM #231 / I14.2) ===
# Culm motion splits at water_surface_y: submerged voxels take a damped
# lateral sway; aerial voxels (and the seed head) pivot as a rod around the
# waterline. Emersed parts skip water-flow sway (#240). World already scales
# tick dt by AccessibilityRuntime.motion_scale + music; amplitude is gated
# again so reduced-motion freezes at rest pose.
#
# Keep as a shape/math plant (extends Node3D) — PA-B10 guild host, not Plant.

extends Node3D
class_name CattailPlant

const VOXEL_SIZE: float = 0.18
## Keep at least this many head voxels after puffing so the silhouette stands.
const MIN_DRIED_HEAD_VOXELS: int = 1
## Aerial hinge peak half-angle (radians) at full motion.
const AERIAL_SWAY_RAD: float = 0.055
## Submerged lateral sway peak (world units) at full motion — deliberately small.
const SUBMERGED_SWAY_AMP: float = 0.014

@export var height_voxels: int = 22
@export var lean_amplitude: float = 0.6
@export var head_voxels: int = 5

var _t: float = 0.0
var _phase: float = 0.0
var stalk_color: Color = Color8(120, 150, 80)
var head_color: Color = Color8(110, 80, 50)
var leaf_color: Color = Color8(95, 140, 75)
# Water surface Y in world space. Seed heads only form above this.
var water_surface_y: float = 6.5

# ---- Dynamic growth state ----
var _current_height: int = 0
var _growth_timer: float = 0.0
var _growth_interval: float = 2.5   # seconds per stalk voxel
var _stalk_voxels: Array[MeshInstance3D] = []
var _head_built: bool = false
var _head_voxels_arr: Array[MeshInstance3D] = []
var _leaves_built: int = 0
var _leaf_pivots: Array[Node3D] = []
# Seed puffing / dried head state (NATURALISM #551).
var _puff_timer: float = 0.0
var _is_mature: bool = false
var _seeds_released: int = 0
var _max_seed_releases: int = 3
var _head_dried: bool = false


func init_at(world_pos: Vector3, stalk_c: Color, head_c: Color, leaf_c: Color) -> void:
	global_position = world_pos
	stalk_color = stalk_c
	head_color = head_c
	leaf_color = leaf_c
	_phase = randf() * TAU
	# Start with just the first couple of stalk voxels.
	for i in mini(3, height_voxels):
		_add_stalk_voxel()


func _add_stalk_voxel() -> void:
	if _current_height >= height_voxels:
		return
	var i: int = _current_height
	var y: float = float(i) * VOXEL_SIZE * 0.95
	var t_frac: float = float(i) / float(maxi(1, height_voxels - 1))
	var lean_x: float = sin(t_frac * PI * 0.7) * lean_amplitude * t_frac
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.5, VOXEL_SIZE * 1.05, VOXEL_SIZE * 0.5))
	var rest := Vector3(lean_x, y, 0)
	mi.position = rest
	mi.set_meta("rest_pos", rest)
	# New growth is slightly lighter.
	var growth_color: Color = stalk_color.lightened(0.1) if _current_height > height_voxels * 0.7 else stalk_color
	mi.material_override = _make_mat(growth_color)
	add_child(mi)
	_stalk_voxels.append(mi)
	_current_height += 1


func _build_seed_head() -> void:
	if _head_built:
		return
	_head_built = true
	var head_base_i: int = int(height_voxels * 0.78)
	for j in head_voxels:
		var y: float = (head_base_i + j) * VOXEL_SIZE * 0.95
		var t_frac: float = float(head_base_i + j) / float(maxi(1, height_voxels - 1))
		var lean_x: float = sin(t_frac * PI * 0.7) * lean_amplitude * t_frac
		var mi := MeshInstance3D.new()
		var end_cap: bool = (j == 0 or j == head_voxels - 1)
		var rad: float = VOXEL_SIZE * (0.82 if end_cap else 1.12)
		mi.mesh = VoxelMat.get_box(Vector3(rad, VOXEL_SIZE * 0.96, rad))
		var rest := Vector3(lean_x, y, 0)
		mi.position = rest
		mi.set_meta("rest_pos", rest)
		mi.set_meta("rest_scale", Vector3.ONE)
		# Top + bottom voxels of the head are slightly darker and tapered.
		var col: Color = head_color.darkened(0.18) if end_cap else head_color
		mi.material_override = _make_mat(col)
		add_child(mi)
		_head_voxels_arr.append(mi)


func _add_leaf_blade(leaf_index: int) -> void:
	# Anchor the leaf base at the actual stalk position (including lean_x).
	var base_y: float = float(_current_height) * VOXEL_SIZE * 0.95
	var base_t: float = float(_current_height) / float(maxi(1, height_voxels - 1))
	var base_x: float = sin(base_t * PI * 0.7) * lean_amplitude * base_t
	var leaf_angle: float = (float(leaf_index) / 3.0) * TAU + 0.35
	var leaf_pivot := Node3D.new()
	var rest := Vector3(base_x, base_y, 0.0)
	leaf_pivot.position = rest
	leaf_pivot.set_meta("rest_pos", rest)
	leaf_pivot.rotation.y = leaf_angle
	leaf_pivot.rotation.z = -0.36
	add_child(leaf_pivot)
	_leaf_pivots.append(leaf_pivot)
	var blade_len: int = 6
	for j in blade_len:
		var bt: float = float(j) / float(maxi(1, blade_len - 1))
		var ly: float = float(j) * VOXEL_SIZE * 0.80
		var arch_x: float = bt * bt * VOXEL_SIZE * 0.65
		var mi := MeshInstance3D.new()
		var taper: float = 1.0 - bt * 0.68
		mi.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.82 * taper,
			VOXEL_SIZE * 0.94,
			VOXEL_SIZE * 0.16,
		))
		mi.position = Vector3(arch_x, ly, 0.0)
		mi.rotation.z = -bt * 0.32
		mi.material_override = _make_mat(leaf_color.lightened(bt * 0.08))
		leaf_pivot.add_child(mi)


func tick(dt: float) -> void:
	_t += dt

	# ---- Incremental growth ----
	_growth_timer += dt
	if _current_height < height_voxels and _growth_timer >= _growth_interval:
		_growth_timer = 0.0
		_add_stalk_voxel()

		# Add leaves at milestones (roughly every 1/3 of height).
		if _leaves_built < 3:
			@warning_ignore("integer_division")
			var leaf_milestone: int = (height_voxels / 3) * (_leaves_built + 1)
			if _current_height >= leaf_milestone:
				_add_leaf_blade(_leaves_built)
				_leaves_built += 1

	# Build seed head only when the top of the stalk has emerged above the
	# water surface. Real cattails produce seed heads in the air, not
	# underwater. Check by comparing the world-space Y of the stalk tip
	# against the water surface.
	var tip_world_y: float = global_position.y + float(_current_height) * VOXEL_SIZE * 0.95
	if not _head_built and _current_height >= int(height_voxels * 0.8) \
			and tip_world_y >= water_surface_y:
		_build_seed_head()

	# ---- Maturity + seed puffing (only above water) ----
	if _current_height >= height_voxels and _head_built \
			and tip_world_y >= water_surface_y:
		_is_mature = true
		_puff_timer += dt
		# Every 15-20 seconds, release a fluff mote; dried spike persists.
		if _puff_timer >= 18.0 and _seeds_released < _max_seed_releases:
			_puff_timer = 0.0
			_seeds_released += 1
			_puff_seed()

	_apply_waterline_hinge()


## Local Y of the waterline in plant space (hinge height).
func hinge_local_y() -> float:
	return water_surface_y - global_position.y


func is_head_dried() -> bool:
	return _head_dried


func dried_head_voxel_count() -> int:
	return _head_voxels_arr.size()


func _apply_waterline_hinge() -> void:
	# NATURALISM #231 — airline hinge. #240 — emersed skips water sway.
	var motion: float = AccessibilityRuntime.plant_sway_mult(1.0)
	var hinge_y: float = hinge_local_y()
	var aerial_z: float = sin(_t * 1.15 + _phase) * AERIAL_SWAY_RAD * motion
	var aerial_x: float = cos(_t * 0.88 + _phase * 1.27) * AERIAL_SWAY_RAD * 0.55 * motion
	var sub_amp: float = sin(_t * 0.52 + _phase) * SUBMERGED_SWAY_AMP * motion

	for mi in _stalk_voxels:
		if not is_instance_valid(mi):
			continue
		_place_hinged(mi, hinge_y, aerial_z, aerial_x, sub_amp)

	for mi in _head_voxels_arr:
		if not is_instance_valid(mi):
			continue
		# Seed heads are aerial-only by construction; still route through hinge.
		_place_hinged(mi, hinge_y, aerial_z, aerial_x, sub_amp)

	for pivot in _leaf_pivots:
		if not is_instance_valid(pivot):
			continue
		_place_hinged(pivot, hinge_y, aerial_z, aerial_x, sub_amp)


func _place_hinged(node: Node3D, hinge_y: float, aerial_z: float, aerial_x: float,
		sub_amp: float) -> void:
	var rest: Vector3 = node.get_meta("rest_pos", node.position) as Vector3
	if rest.y <= hinge_y:
		# Submerged: soft current damp, no aerial gust lever.
		var height_frac: float = 0.0
		if hinge_y > 0.001:
			height_frac = clampf(rest.y / hinge_y, 0.0, 1.0)
		node.position = rest + Vector3(sub_amp * height_frac, 0.0, sub_amp * 0.35 * height_frac)
	else:
		# Aerial: rotate around the waterline hinge point.
		var above := Vector3(rest.x, rest.y - hinge_y, rest.z)
		var swung: Vector3 = above.rotated(Vector3.FORWARD, aerial_z).rotated(Vector3.RIGHT, aerial_x)
		node.position = Vector3(0.0, hinge_y, 0.0) + swung


func _puff_seed() -> void:
	if _head_voxels_arr.is_empty():
		return
	var start: Vector3 = global_position
	# Release a fluff mote; only free a head voxel when more than the dried
	# minimum remain so the standing spike silhouette persists (#551).
	if _head_voxels_arr.size() > MIN_DRIED_HEAD_VOXELS:
		var v: MeshInstance3D = _head_voxels_arr.pop_back()
		if is_instance_valid(v):
			start = v.global_position
			v.queue_free()
	else:
		var keep: MeshInstance3D = _head_voxels_arr[_head_voxels_arr.size() - 1]
		if is_instance_valid(keep):
			start = keep.global_position
	var world: Node = _find_seed_world()
	if world != null:
		world.begin_cattail_puff(start)
	_apply_dried_head_look()


func _apply_dried_head_look() -> void:
	_head_dried = true
	for mi in _head_voxels_arr:
		if not is_instance_valid(mi):
			continue
		mi.material_override = _make_mat(head_color.darkened(0.45))
		var rest_scale: Vector3 = mi.get_meta("rest_scale", Vector3.ONE) as Vector3
		mi.scale = rest_scale * Vector3(0.70, 0.94, 0.70)


func _find_seed_world() -> Node:
	var cursor: Node = get_parent()
	while cursor != null:
		if cursor.has_method("begin_cattail_puff"):
			return cursor
		cursor = cursor.get_parent()
	return null


func ecology_biomass() -> float:
	return float(_stalk_voxels.size() + _head_voxels_arr.size() + _leaves_built * 5)


func ecology_nutrient_demand() -> float:
	return 0.34


func ecology_graze(amount: int) -> int:
	var removed: int = 0
	for _i in amount:
		var target: MeshInstance3D = null
		if not _head_voxels_arr.is_empty():
			target = _head_voxels_arr.pop_back()
		elif not _stalk_voxels.is_empty():
			target = _stalk_voxels.pop_back()
			_current_height = maxi(0, _current_height - 1)
		if target == null:
			break
		if is_instance_valid(target):
			target.queue_free()
		removed += 1
	return removed


func ecology_die() -> void:
	queue_free()


func _make_mat(c: Color) -> Material:
	return VoxelMat.make_foliage(c)
