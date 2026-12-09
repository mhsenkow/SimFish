extends Node3D
class_name WasteParticleBatch

# PERFORMANCE_REALTIME #72 — one MultiMesh draw for all waste/food particles.
# VISUAL_TRUTH_500 #331 shrimp pellet profiles, #353 far-tier debris LOD.

const SLOT_NONE: int = -1
const CAP: int = 240

const FAR_LOD_DISTANCE: float = 14.0
const LOD_NEAR: int = 0
const LOD_FAR: int = 1
const FAR_IMPOSTER_SCALE_MUL: float = 1.28
const FAR_LOD_MOVE_EPS: float = 0.075

const PROFILE_FISH_CHIP := &"fish_chip"
const PROFILE_SHRIMP_PELLET := &"shrimp_pellet"
const PROFILE_SNAIL_PELLET := &"snail_pellet"
const PROFILE_PLANT_CHIP := &"plant_chip"
const PROFILE_FOOD_FLAKE := &"food_flake"
const PROFILE_FOOD_PELLET := &"food_pellet"
const PROFILE_FOOD_WORM := &"food_worm"
const PROFILE_FOOD_WAFER := &"food_wafer"

var _mmi: MultiMeshInstance3D = null
var _mm: MultiMesh = null
var _free_slots: Array[int] = []
var _slot_owner: Array[WasteParticle] = []
var _xforms: Array[Transform3D] = []
var _colors: PackedColorArray = PackedColorArray()
var _far_slot_pos: Array[Vector3] = []
var _dirty: bool = false


func _init() -> void:
	_build_mesh()


func _ready() -> void:
	if _mm == null:
		_build_mesh()


static func debris_profile_kind(particle_kind: int, food_subtype: int = 0) -> StringName:
	match particle_kind:
		WasteParticle.KIND_SHRIMP:
			return PROFILE_SHRIMP_PELLET
		WasteParticle.KIND_SNAIL:
			return PROFILE_SNAIL_PELLET
		WasteParticle.KIND_PLANT:
			return PROFILE_PLANT_CHIP
		WasteParticle.KIND_FOOD:
			match food_subtype:
				WasteParticle.FOOD_SUB_FLAKE:
					return PROFILE_FOOD_FLAKE
				WasteParticle.FOOD_SUB_WORM:
					return PROFILE_FOOD_WORM
				WasteParticle.FOOD_SUB_WAFER:
					return PROFILE_FOOD_WAFER
				_:
					return PROFILE_FOOD_PELLET
		_:
			return PROFILE_FISH_CHIP


static func lod_tier_for_distance(distance: float) -> int:
	if distance >= FAR_LOD_DISTANCE:
		return LOD_FAR
	return LOD_NEAR


static func scale_profile_for(particle_kind: int, food_subtype: int, size: float,
		lod_tier: int) -> Vector3:
	var s: float = maxf(size, 0.001)
	var shape: Vector3
	match particle_kind:
		WasteParticle.KIND_SHRIMP:
			# Short cylinder read on the shared voxel cube (331).
			shape = Vector3(s * 0.44, s * 0.92, s * 0.44)
		WasteParticle.KIND_SNAIL:
			shape = Vector3(s * 0.62, s * 0.48, s * 0.62)
		WasteParticle.KIND_PLANT:
			shape = Vector3(s * 1.05, s * 0.35, s * 0.85)
		WasteParticle.KIND_FOOD:
			match food_subtype:
				WasteParticle.FOOD_SUB_FLAKE:
					shape = Vector3(s * 1.85, s * 0.18, s * 1.35)
				WasteParticle.FOOD_SUB_WORM:
					shape = Vector3(s * 0.35, s * 0.35, s * 1.8)
				WasteParticle.FOOD_SUB_WAFER:
					shape = Vector3(s * 1.6, s * 0.28, s * 1.6)
				_:
					shape = Vector3(s * 0.72, s * 0.72, s * 0.72)
		_:
			shape = Vector3(s, s, s)
	if lod_tier == LOD_FAR:
		var avg: float = (shape.x + shape.y + shape.z) / 3.0 * FAR_IMPOSTER_SCALE_MUL
		return Vector3(avg, avg, avg)
	return shape


func _build_mesh() -> void:
	if _mm != null:
		return
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = VoxelMat.get_box(Vector3.ONE)
	_mm.instance_count = CAP
	_mm.visible_instance_count = CAP
	_slot_owner.resize(CAP)
	_xforms.resize(CAP)
	_colors.resize(CAP)
	_far_slot_pos.resize(CAP)
	for i in CAP:
		var hidden := _hidden_transform()
		_xforms[i] = hidden
		_colors[i] = Color.WHITE
		_far_slot_pos[i] = Vector3.ZERO
		_mm.set_instance_transform(i, hidden)
		_mm.set_instance_color(i, Color.WHITE)
		_free_slots.append(i)
	_mmi = MultiMeshInstance3D.new()
	_mmi.name = "WasteMM"
	_mmi.multimesh = _mm
	_mmi.material_override = VoxelMat.make_voxel_mm()
	_mmi.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 40, 120))
	add_child(_mmi)


static func _hidden_transform() -> Transform3D:
	return Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO)


func claim_slot(w: WasteParticle) -> int:
	if _free_slots.is_empty() or w == null:
		return SLOT_NONE
	var slot: int = _free_slots.pop_back()
	_slot_owner[slot] = w
	return slot


func release_slot(slot: int) -> void:
	if slot < 0 or slot >= CAP:
		return
	_slot_owner[slot] = null
	var hidden := _hidden_transform()
	_xforms[slot] = hidden
	_colors[slot] = Color.WHITE
	_far_slot_pos[slot] = Vector3.ZERO
	_mm.set_instance_transform(slot, hidden)
	_dirty = true
	_free_slots.append(slot)


func sync_slot(slot: int, world_pos: Vector3, size: float, color: Color,
		particle_kind: int = WasteParticle.KIND_FISH,
		food_subtype: int = WasteParticle.FOOD_SUB_PELLET) -> void:
	if slot < 0 or slot >= CAP or _mm == null:
		return
	var dist: float = _camera_distance_to(world_pos)
	var tier: int = lod_tier_for_distance(dist)
	if tier == LOD_FAR:
		var eps_sq: float = FAR_LOD_MOVE_EPS * FAR_LOD_MOVE_EPS
		if _far_slot_pos[slot].distance_squared_to(world_pos) <= eps_sq:
			return
	_far_slot_pos[slot] = world_pos
	var shape: Vector3 = scale_profile_for(particle_kind, food_subtype, size, tier)
	var xform := Transform3D(Basis().scaled(shape), world_pos)
	var draw_color: Color = color
	if tier == LOD_FAR:
		draw_color = color.lerp(color.darkened(0.12), 0.35)
	_xforms[slot] = xform
	_colors[slot] = draw_color
	_mm.set_instance_transform(slot, xform)
	_mm.set_instance_color(slot, draw_color)
	_dirty = true


func _camera_distance_to(world_pos: Vector3) -> float:
	if not is_inside_tree():
		return 0.0
	var vp: Viewport = get_viewport()
	if vp == null:
		return 0.0
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null:
		return 0.0
	return cam.global_position.distance_to(world_pos)


func flush_blit() -> void:
	if not _dirty or _mm == null:
		return
	# macOS: keep per-instance path (sync_slot already wrote); bulk blit
	# has been a Metal corruption vector under load.
	if OS.get_name() == "macOS":
		_dirty = false
		return
	var xforms_arr: Array = []
	xforms_arr.assign(_xforms)
	MultiMeshBufferBlit.upload(_mm, xforms_arr, _colors, PackedColorArray(), CAP, false)
	_dirty = false


func mesh_instance_count() -> int:
	return 1 if _mmi != null else 0