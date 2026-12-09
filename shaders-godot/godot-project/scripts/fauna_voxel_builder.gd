# Batches fauna voxels into per-pivot MultiMesh draw calls (same pattern as plants).
#
# Sub-voxel placement (VISUAL_TRUTH_500 #009): pivot-local `pos` values are free
# floats where 1.0 is one full cell. HALF_STEP and QUARTER_STEP name the usual
# nudges for stepped silhouettes (rounded eyes, fillets, shell layers) at zero
# extra instance cost. snap_subvoxel() quantizes computed coordinates to that
# grid; add_voxel(..., sub_offset) adds a fine offset on top of integer-lattice
# `pos` when callers prefer not to fold fractions into the base cell.
#
# class_name intentionally omitted — fish.gd / shrimp.gd preload this via
# `const FaunaVoxelBuilder = preload(...)` and use the const as a type
# annotation. Keeping a class_name on top of that fires SHADOWED_GLOBAL_IDENTIFIER
# warnings on every reload. The const itself is a valid type in Godot 4
# variable annotations, so removing class_name doesn't break anything.
extends RefCounted

const _FaunaSpeciesBatchScript = preload("res://scripts/fauna_species_batch.gd")

const HALF_STEP: float = 0.5
const QUARTER_STEP: float = 0.25

var _batches: Dictionary = {}
var _pivot_seq: Dictionary = {}
var handles: Array = []
var _species_batch: bool = false
var _world_parent: Node3D = null
var _species: String = ""
var _subspecies: String = ""
# The shader's lateral body ripple is a fish's swimming wave. Creatures that
# don't swim by bending sideways (crustaceans flex in pitch) turn it off,
# which writes a zero bend weight for every voxel they build.
var lateral_body_wave: bool = true


func enable_species_batch(world_parent: Node3D, species: String, subspecies: String = "") -> void:
	_species_batch = true
	_world_parent = world_parent
	_species = species
	_subspecies = subspecies


func add_voxel(parent: Node3D, pos: Vector3, size: Vector3, mat: Material,
		sub_offset: Vector3 = Vector3.ZERO) -> void:
	if parent == null:
		return
	var place: Vector3 = pos + sub_offset
	if not place.is_finite() or not size.is_finite():
		push_warning("FaunaVoxelBuilder.add_voxel: non-finite place=%s or size=%s on %s, skipping voxel." \
			% [place, size, String(parent.name) if parent != null else "?"])
		return
	var albedo: Color = VoxelMat.fauna_color_from_material(mat)
	var bend_w: float = _bone_bend_weight(parent) if lateral_body_wave else 0.0
	# INSTANCE_CUSTOM contract (fauna_mm_common.gdshaderinc): r = bend weight
	# in the fraction + bioluminescence in the integer part, g = belly flash
	# in the fraction (the integer part is the GPU bone-palette slot, stamped
	# by fauna_species_batch.track_sync on skinned batches), b = display
	# vibrancy, a = iridescence in the fraction (the integer part is the
	# per-fish motion quiet level, 0 here). This used to write the
	# iridescence into g (read as belly flash) and 1.0 into a (read as FULL
	# iridescence on every voxel), and bend in r was read as bioluminescence,
	# washing every tail pale blue.
	var inst_custom: Color = Color(pack_custom_r(bend_w, 0.0), 0.0, 0.0, 0.0)
	if mat is ShaderMaterial:
		var irid_v: Variant = (mat as ShaderMaterial).get_shader_parameter("irid_strength")
		if irid_v != null:
			inst_custom.a = clampf(float(irid_v), 0.0, 0.99)
	var xform := Transform3D(Basis.from_scale(size), place)
	if _species_batch and _world_parent != null and _species != "" \
			and _FaunaSpeciesBatchScript.active():
		var h: VoxelBatch.Handle = _FaunaSpeciesBatchScript.register_instance(
			_world_parent, _species, Transform3D.IDENTITY, albedo, inst_custom.r, _subspecies)
		if h != null:
			h.set_meta("fauna_bend", bend_w)
			h.set_meta("fauna_custom_a", inst_custom.a)
			h.set_custom_data(inst_custom)
			h.set_meta("orig_color", albedo)
			_FaunaSpeciesBatchScript.track_sync(parent, xform, h)
			handles.append(h)
		return
	var key: String = str(parent.get_instance_id())
	if not _batches.has(key):
		_batches[key] = VoxelBatch.new(parent, VoxelMat.make_fauna_mm(), 24, true)
		_pivot_seq[key] = 0
	var batch: VoxelBatch = _batches[key]
	var h2: VoxelBatch.Handle = batch.add(xform, albedo)
	h2.set_meta("fauna_bend", bend_w)
	h2.set_meta("fauna_custom_a", inst_custom.a)
	h2.set_custom_data(inst_custom)
	h2.set_meta("orig_color", albedo)
	handles.append(h2)


func flush_all() -> void:
	if _species_batch:
		_FaunaSpeciesBatchScript.sync_all()
		return
	for batch: VoxelBatch in _batches.values():
		batch.flush()


func get_batches() -> Array:
	if _species_batch:
		return _FaunaSpeciesBatchScript.batches_for(_species, _subspecies)
	return _batches.values()


# COLOR.a describes fin tissue in the opaque shader. Mood/age color washes
# must change pigment without turning a delicate membrane into solid tissue.
static func set_handle_color(handle: VoxelBatch.Handle, color: Color) -> void:
	color.a = handle_orig_color(handle).a
	handle.set_color(color)


static func handle_orig_color(h: VoxelBatch.Handle) -> Color:
	if h == null:
		return Color.WHITE
	if h.has_meta("orig_color"):
		return h.get_meta("orig_color")
	return h.base_color


# Pack INSTANCE_CUSTOM.r: bend weight (0..1, static per voxel) in the
# fraction, bioluminescence (0..1, per fish) in 1/32 integer steps. The shader
# unpacks with fract()/floor(). Bend is capped below 1.0 so fract() never
# wraps a full-weight tail voxel to zero.
# The per-pivot MultiMesh instances this builder made (empty when voxels went
# to a shared species batch). A creature sets per-instance shader uniforms on
# these, such as the fish wave phase.
func pivot_instances() -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	for key in _batches:
		var b: VoxelBatch = _batches[key]
		if b != null and is_instance_valid(b.mmi):
			out.append(b.mmi)
	return out


static func pack_custom_r(bend: float, biolum: float) -> float:
	return floorf(clampf(biolum, 0.0, 1.0) * 32.0 + 0.5) + clampf(bend, 0.0, 0.995)


# Quantize pivot-local placement to quarter- or half-cell steps (#009).
static func snap_subvoxel(pos: Vector3, step: float = QUARTER_STEP) -> Vector3:
	if step <= 0.0 or not is_finite(step):
		return pos
	return Vector3(snappedf(pos.x, step), snappedf(pos.y, step), snappedf(pos.z, step))


static func _bone_bend_weight(parent: Node3D) -> float:
	if parent == null:
		return 0.2
	var pname: String = String(parent.name)
	# Soft chains (#223/#227/#228) and face/pelvic pivots must not pick up the
	# lateral body wave — they ride the head/body already.
	if pname.begins_with("Barbel") or pname.begins_with("Feeler") \
			or pname.begins_with("Veil") \
			or pname in ["EyeLeft", "EyeRight", "Jaw", "OperculumL", "OperculumR",
				"PelvicL", "PelvicR", "Adipose", "Dorsal2"]:
		return 0.0
	match pname:
		"Head":
			return 0.08
		"BodyMid":
			return 0.42
		"TailPivot", "Tail":
			return 1.0
		"GillPivot", "PectoralL", "PectoralR", "Dorsal", "Anal", \
		"PecLeft", "PecRight", "DorsalPivot", "AnalPivot", "Dorsal2":
			return 0.72
		_:
			return 0.22
