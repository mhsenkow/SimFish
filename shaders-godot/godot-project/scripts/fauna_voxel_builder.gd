# Batches fauna voxels into per-pivot MultiMesh draw calls (same pattern as plants).
#
# Fish silhouette stamps (VISUAL_TRUTH_500 #217–#218, #221, #222, #225, #227, #232,
# #230, #233, #234, #238–#241, #246, #249, #251, #253, #255–#258): sucker discs,
# gravid belly + spot, elder sag + fin fray, mouth teeth/beak, pleco ridges,
# barbel root pits, nuchal humps, ventral keels, female belly depth, lateral line,
# flattened discs, sailfin + shark dorsal templates, crowntail fin-edge notches,
# snout templates, gourami feelers, hatchet keel, elephantnose schnauzenorgan,
# pectoral bumps, angel + betta pelvic streamers, and swordtail swords — static cells via
# add_voxel(); fish.gd calls the stamp_* helpers (wired from fish.gd _build_body
# in the same VISUAL_TRUTH wave).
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

const SNOUT_UPTURNED: StringName = &"upturned"
const SNOUT_POINTED: StringName = &"pointed"
const SNOUT_BLUNT: StringName = &"blunt"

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
			or pname.begins_with("Veil") or pname.begins_with("Streamer") \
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


# ---- VISUAL_TRUTH §07 fish-form silhouette stamps (#218–#257) ----


static func body_wants_ventral_keel_row(
		body_shape: String,
		body_depth_factor: float,
		body_width_factor: float,
		species: String,
) -> bool:
	if body_shape == "compressed":
		return true
	var sp: String = species.to_lower()
	if sp.contains("angelfish") or sp.contains("discus") or sp.contains("hatchet"):
		return true
	return body_depth_factor >= 1.32 and body_width_factor <= 0.92


func stamp_compressed_ventral_keel_row(
		body_mid: Node3D,
		v: float,
		seg_widths: Array[float],
		ventral_profile: float,
		stage_body_depth: float,
		body_shape: String,
		body_depth_factor: float,
		body_width_factor: float,
		species: String,
		mat_keel: Material,
) -> void:
	if body_mid == null or mat_keel == null or v <= 0.0:
		return
	if not body_wants_ventral_keel_row(body_shape, body_depth_factor, body_width_factor, species):
		return
	var hull_qs: float = v * QUARTER_STEP
	var hull_hs: float = v * HALF_STEP
	for i in seg_widths.size():
		var bw: float = seg_widths[i]
		var bz: float = float(i) * v
		var belly_drop: float = v * bw * 0.52 * stage_body_depth * ventral_profile
		var keel_y: float = -belly_drop
		for x_side in [-1.0, 1.0]:
			add_voxel(body_mid,
				Vector3(x_side * v * 0.10 * bw, keel_y, bz),
				Vector3(v * 0.05, v * 0.14 * stage_body_depth, v * 0.58),
				mat_keel,
				Vector3(x_side * hull_qs * 0.28, -hull_qs * 0.42, hull_qs * 0.12))
		add_voxel(body_mid,
			Vector3(0.0, keel_y, bz),
			Vector3(v * 0.07, v * 0.08 * stage_body_depth, v * 0.62),
			mat_keel,
			Vector3(0.0, -hull_hs * 0.38, hull_qs * 0.18))


static func resolve_snout_profile_key(
		mouth_orientation: int,
		snout_pointed: bool,
		snout_length_factor: float,
		body_shape: String,
		ventral_profile: float,
		species: String,
) -> StringName:
	if mouth_orientation < 0:
		return SNOUT_UPTURNED
	var sp: String = species.to_lower()
	if sp.contains("hatchet"):
		return SNOUT_UPTURNED
	if snout_pointed or snout_length_factor > 1.05 \
			or sp.contains("glassdart") or sp.contains("pencil"):
		return SNOUT_POINTED
	if body_shape == "globiform" or ventral_profile > 1.12 or sp.contains("puffer"):
		return SNOUT_BLUNT
	if mouth_orientation > 0:
		return SNOUT_BLUNT
	return SNOUT_POINTED if snout_pointed else SNOUT_BLUNT


# Nose-cell offset templates for the forward muzzle anchor on Head (#232).
# Returns muzzle_sub_offset / muzzle_size_scale plus optional extra nose cells.
static func _snout_offset_profile(
		profile: StringName,
		v: float,
		hp: float,
) -> Dictionary:
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	var out: Dictionary = {
		"muzzle_sub_offset": Vector3.ZERO,
		"muzzle_size_scale": Vector3.ONE,
		"extras": [] as Array[Dictionary],
	}
	match profile:
		SNOUT_UPTURNED:
			out["muzzle_sub_offset"] = Vector3(0.0, hs * 0.55 + v * 0.04 * hp, -qs * 0.35)
			out["muzzle_size_scale"] = Vector3(0.92, 0.88, 0.9)
			(out["extras"] as Array[Dictionary]).append({
				"pos": Vector3(0.0, v * 0.08 * hp, -3.08 * v),
				"size": Vector3(v * 0.28 * hp, v * 0.22 * hp, v * 0.32 * hp),
				"sub_offset": Vector3(0.0, qs * 0.4, -qs * 0.2),
				"layer": "body",
			})
		SNOUT_POINTED:
			out["muzzle_sub_offset"] = Vector3(0.0, qs * 0.12, -qs * 0.42)
			out["muzzle_size_scale"] = Vector3(0.78, 0.82, 1.18)
			(out["extras"] as Array[Dictionary]).append({
				"pos": Vector3(0.0, v * 0.02 * hp, -3.32 * v),
				"size": Vector3(v * 0.24 * hp, v * 0.26 * hp, v * 0.42 * hp),
				"sub_offset": Vector3(0.0, qs * 0.15, -hs * 0.28),
				"layer": "body",
			})
			(out["extras"] as Array[Dictionary]).append({
				"pos": Vector3(0.0, v * 0.14 * hp, -3.26 * v),
				"size": Vector3(v * 0.16 * hp, v * 0.10 * hp, v * 0.34 * hp),
				"sub_offset": Vector3(0.0, qs * 0.22, -qs * 0.18),
				"layer": "top",
			})
		_:
			out["muzzle_sub_offset"] = Vector3(0.0, -qs * 0.22, qs * 0.18)
			out["muzzle_size_scale"] = Vector3(1.12, 1.08, 0.82)
			(out["extras"] as Array[Dictionary]).append({
				"pos": Vector3(0.0, -v * 0.04 * hp, -2.92 * v),
				"size": Vector3(v * 0.48 * hp, v * 0.36 * hp, v * 0.30 * hp),
				"sub_offset": Vector3(0.0, -qs * 0.18, qs * 0.12),
				"layer": "body",
			})
	return out


static func snout_muzzle_voxel(
		profile: StringName,
		v: float,
		hp: float,
		muzzle_frac: float,
) -> Dictionary:
	var base_pos := Vector3(0.0, -v * 0.06 * hp, -2.5 * v - v * 0.45 * hp * muzzle_frac)
	var base_size := Vector3(v * 0.62 * hp, v * 0.58 * hp, v * 0.34 * hp * muzzle_frac)
	var tpl: Dictionary = _snout_offset_profile(profile, v, hp)
	var scale: Vector3 = tpl["muzzle_size_scale"] as Vector3
	return {
		"pos": base_pos,
		"size": Vector3(base_size.x * scale.x, base_size.y * scale.y, base_size.z * scale.z),
		"sub_offset": tpl["muzzle_sub_offset"] as Vector3,
	}


func stamp_snout_profile_cells(
		head: Node3D,
		profile: StringName,
		v: float,
		hp: float,
		mat_body: Material,
		mat_top: Material,
) -> void:
	if head == null or v <= 0.0:
		return
	var nose: Dictionary = _snout_offset_profile(profile, v, hp)
	var extras: Array[Dictionary] = nose["extras"] as Array[Dictionary]
	for cell: Dictionary in extras:
		var layer: String = String(cell.get("layer", "body"))
		var mat_use: Material = mat_top if layer == "top" else mat_body
		if mat_use == null:
			continue
		add_voxel(head, cell["pos"] as Vector3, cell["size"] as Vector3, mat_use,
				cell.get("sub_offset", Vector3.ZERO) as Vector3)


func stamp_pectoral_shoulder_bumps(
		body_mid: Node3D,
		v: float,
		stage_body_depth: float,
		mat_bump: Material,
) -> void:
	if body_mid == null or mat_bump == null or v <= 0.0:
		return
	var hs: float = v * HALF_STEP
	var bump_z: float = v * 0.2
	var bump_y: float = v * 0.06 * stage_body_depth
	for x_side in [-1.0, 1.0]:
		add_voxel(body_mid,
			Vector3(x_side * v * 0.48, bump_y, bump_z),
			Vector3(v * 0.13, v * 0.17 * stage_body_depth, v * 0.24),
			mat_bump,
			Vector3(x_side * hs * 0.26, hs * 0.14, -hs * 0.08))


static func swordtail_male_wants_lower_sword(species: String, sex: int) -> bool:
	return sex == 0 and species.to_lower().contains("swordtail")


func stamp_swordtail_lower_sword(
		tail_pivot: Node3D,
		v: float,
		fin_length: float,
		tail_fork: float,
		species: String,
		sex: int,
		tail_shape: int,
		mat_sword: Material,
		mat_sword_edge: Material = null,
) -> void:
	if tail_pivot == null or mat_sword == null or v <= 0.0:
		return
	if not swordtail_male_wants_lower_sword(species, sex):
		return
	var fl: float = maxf(fin_length, 1.0)
	var tf: float = maxf(tail_fork, 0.85)
	var edge_mat: Material = mat_sword_edge if mat_sword_edge != null else mat_sword
	var tip_z: float = v * (2.05 if tail_shape == 9 else 1.95) * fl
	var mid_z: float = v * (1.05 if tail_shape == 9 else 0.95) * fl
	add_voxel(tail_pivot,
		Vector3(0.0, -v * 0.28 * tf, mid_z),
		Vector3(v * 0.10, v * 0.16, v * (0.44 if tail_shape == 9 else 0.52) * fl),
		mat_sword)
	add_voxel(tail_pivot,
		Vector3(0.0, -v * 0.42 * tf, tip_z),
		Vector3(v * 0.07, v * 0.10, v * (0.72 if tail_shape == 9 else 0.82) * fl),
		mat_sword)
	add_voxel(tail_pivot,
		Vector3(0.0, -v * 0.46 * tf, tip_z + v * 0.18 * fl),
		Vector3(v * 0.05, v * 0.06, v * 0.38 * fl),
		edge_mat,
		Vector3(0.0, -v * QUARTER_STEP * 0.2, v * 0.06 * fl))


static func species_barbel_root_pairs(species: String, barbel_count: int) -> int:
	var sp: String = species.to_lower()
	if sp.contains("cory"):
		return 3
	if sp.contains("loach") or sp.contains("kuhli") or sp.contains("mudsifter") \
			or sp.contains("botia"):
		return 4
	if barbel_count <= 0:
		return 0
	@warning_ignore("integer_division")
	return clampi(barbel_count / 2, 1, 4)


func stamp_barbel_root_pits(
		head: Node3D,
		v: float,
		hp: float,
		barbel_count: int,
		species: String,
		mouth_y: float,
		mat_pit: Material,
) -> void:
	if head == null or mat_pit == null or v <= 0.0 or barbel_count <= 0:
		return
	var pairs: int = species_barbel_root_pairs(species, barbel_count)
	if pairs <= 0:
		return
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	var pit_y: float = mouth_y - v * 0.12 * hp
	var pit_z: float = -2.82 * v
	for p in pairs:
		var x_off: float = 0.24
		if pairs > 1:
			x_off = lerpf(0.16, 0.34, float(p) / float(pairs - 1))
		for x_side in [-1.0, 1.0]:
			add_voxel(head,
				Vector3(x_side * x_off * v * hp, pit_y, pit_z),
				Vector3(v * 0.09 * hp, hs * 0.82, v * 0.10 * hp),
				mat_pit,
				Vector3(x_side * qs * 0.18, -qs * 0.42, -qs * 0.12))


static func species_wants_sailfin_dorsal(species: String, dorsal_height_factor: float) -> bool:
	var sp: String = species.to_lower()
	if sp.contains("sailfin"):
		return true
	return dorsal_height_factor >= 1.72


func stamp_sailfin_dorsal_fan(
		dorsal_pivot: Node3D,
		v: float,
		dorsal_height_factor: float,
		species: String,
		mat_fin: Material,
		mat_fin_tip: Material,
		mat_fin_edge: Material = null,
) -> void:
	if dorsal_pivot == null or mat_fin == null or mat_fin_tip == null or v <= 0.0:
		return
	if not species_wants_sailfin_dorsal(species, dorsal_height_factor):
		return
	var dh: float = maxf(dorsal_height_factor, 1.55)
	var edge_mat: Material = mat_fin_edge if mat_fin_edge != null else mat_fin_tip
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	var ray_n: int = 6
	for r in ray_n:
		var t: float = float(r) / float(maxi(1, ray_n - 1))
		var rz: float = lerpf(-0.08, 1.05, t) * v
		var fan_w: float = lerpf(0.08, 0.22, sin(t * PI))
		var ray_h: float = v * lerpf(0.38, 1.35, t) * dh
		var ray_mat: Material = mat_fin if r < ray_n - 2 else mat_fin_tip
		add_voxel(dorsal_pivot,
			Vector3(0.0, ray_h, rz),
			Vector3(v * fan_w, v * lerpf(0.28, 0.52, t) * dh, v * 0.22),
			ray_mat,
			Vector3(0.0, hs * 0.22, qs * lerpf(-0.18, 0.22, t)))
		if r == ray_n - 1:
			add_voxel(dorsal_pivot,
				Vector3(0.0, ray_h + v * 0.14 * dh, rz + v * 0.06),
				Vector3(v * 0.05, v * 0.08, v * 0.18), edge_mat,
				Vector3(0.0, qs * 0.15, qs * 0.1))
		elif r % 2 == 0:
			add_voxel(dorsal_pivot,
				Vector3(0.0, ray_h * 0.72, rz + v * 0.05),
				Vector3(v * 0.11, v * 0.06, v * 0.26), mat_fin,
				Vector3(0.0, -qs * 0.1, 0.0))


static func species_wants_crowntail_notches(species: String) -> bool:
	return species.to_lower().contains("crowntail")


func _stamp_crowntail_edge_alternate(parent: Node3D, samples: Array, mat_ray: Material,
		mat_gap: Material, qs: float) -> void:
	if parent == null or mat_ray == null or mat_gap == null:
		return
	for i in samples.size():
		var cell: Dictionary = samples[i] as Dictionary
		var use_gap: bool = i % 2 == 1
		var mat_use: Material = mat_gap if use_gap else mat_ray
		var sub: Vector3 = cell.get("sub_offset", Vector3.ZERO) as Vector3
		if use_gap:
			sub += Vector3(0.0, qs * float(cell.get("gap_y", 0.0)), qs * 0.35)
		add_voxel(parent, cell["pos"] as Vector3, cell["size"] as Vector3, mat_use, sub)


func stamp_crowntail_fin_notches(
		tail_pivot: Node3D,
		dorsal_pivot: Node3D,
		anal_pivot: Node3D,
		v: float,
		fin_length: float,
		tail_fork: float,
		dorsal_height_factor: float,
		species: String,
		mat_fin_edge: Material,
		mat_fin_tip: Material,
) -> void:
	if v <= 0.0 or not species_wants_crowntail_notches(species):
		return
	if mat_fin_edge == null or mat_fin_tip == null:
		return
	var fl: float = maxf(fin_length, 1.0)
	var tf: float = maxf(tail_fork, 0.85)
	var dh: float = maxf(dorsal_height_factor, 1.0)
	var qs: float = v * QUARTER_STEP
	if tail_pivot != null:
		var tail_samples: Array = []
		for i in 6:
			var fork_y: float = lerpf(0.72, 1.38, float(i) / 5.0) * tf
			var fork_z: float = lerpf(0.85, 1.55, float(i) / 5.0) * fl
			for y_sign in [-1.0, 1.0]:
				tail_samples.append({
					"pos": Vector3(0.0, y_sign * v * fork_y, v * fork_z),
					"size": Vector3(v * 0.09, v * 0.16, v * (0.32 + 0.05 * float(i))),
					"gap_y": y_sign * 0.22,
				})
		_stamp_crowntail_edge_alternate(tail_pivot, tail_samples, mat_fin_tip, mat_fin_edge, qs)
	if dorsal_pivot != null:
		var dorsal_samples: Array = []
		for i in 5:
			var t: float = float(i) / 4.0
			dorsal_samples.append({
				"pos": Vector3(0.0, v * lerpf(0.42, 1.18, t) * dh, v * lerpf(0.18, 0.92, t)),
				"size": Vector3(v * 0.08, v * 0.14, v * 0.24),
				"gap_y": 0.18,
			})
		_stamp_crowntail_edge_alternate(dorsal_pivot, dorsal_samples, mat_fin_tip, mat_fin_edge, qs)
	if anal_pivot != null:
		var anal_samples: Array = []
		for i in 4:
			var t: float = float(i) / 3.0
			anal_samples.append({
				"pos": Vector3(0.0, -v * lerpf(0.38, 1.05, t), v * lerpf(0.22, 0.88, t)),
				"size": Vector3(v * 0.08, v * 0.14, v * 0.22),
				"gap_y": -0.16,
			})
		_stamp_crowntail_edge_alternate(anal_pivot, anal_samples, mat_fin_tip, mat_fin_edge, qs)


# Adult angelfish silhouette audit (#256): dorsal–anal span vs nose–caudal length.
static func angel_adult_height_ratio(
		v: float,
		body_depth_factor: float,
		body_elongation: float,
		dorsal_height_factor: float,
		anal_fin_length_factor: float,
		fin_length_factor: float,
		back_arch: float,
		ventral_profile: float,
		head_proportion: float,
		maturity: int,
) -> float:
	if v <= 0.0:
		return 0.0
	var stage: Dictionary = FishGrowth.stage_proportions(maturity)
	var stage_body_depth: float = float(stage.get("body_depth", 1.0))
	var depth: float = maxf(body_depth_factor, 0.85)
	var fl: float = maxf(fin_length_factor, 1.0)
	var hp: float = maxf(head_proportion, 0.85)
	var elong_mix: float = lerpf(1.0, maxf(body_elongation, 0.55), 0.72)
	var length: float = v * (3.35 * hp + 2.2 * fl) * elong_mix
	var fin_h: float = maxf(dorsal_height_factor, anal_fin_length_factor)
	var height: float = v * (
		stage_body_depth * depth * 2.0
		+ (maxf(back_arch, 1.0) + maxf(ventral_profile, 0.85)) * 1.1
		+ fin_h * 1.38
	)
	if length <= 0.0:
		return 0.0
	return height / length


static func angel_body_depth_for_min_ratio(
		body_depth_factor: float,
		body_elongation: float,
		dorsal_height_factor: float,
		anal_fin_length_factor: float,
		fin_length_factor: float,
		back_arch: float,
		ventral_profile: float,
		head_proportion: float,
		maturity: int,
		v: float,
		min_ratio: float = 1.4,
) -> float:
	var depth: float = maxf(body_depth_factor, 0.75)
	var ratio: float = angel_adult_height_ratio(v, depth, body_elongation, dorsal_height_factor,
		anal_fin_length_factor, fin_length_factor, back_arch, ventral_profile, head_proportion,
		maturity)
	if ratio >= min_ratio:
		return depth
	return depth * (min_ratio / maxf(ratio, 0.01))


static func species_wants_angel_pelvic_streamers(species: String, maturity: int) -> bool:
	if maturity < 2:
		return false
	return species.to_lower().contains("angelfish")


func _stamp_static_link_chain(
		parent: Node3D,
		root_pos: Vector3,
		link_local: Array,
		link_size: Array,
		mat: Material,
		name_prefix: String,
		sub_offsets: Array = [],
) -> void:
	if parent == null or mat == null or link_size.is_empty():
		return
	var subs: Array = sub_offsets
	var cur: Node3D = parent
	for i in link_size.size():
		var link := Node3D.new()
		link.name = "%s%d" % [name_prefix, i]
		if i == 0:
			link.position = root_pos
		else:
			var li: int = i - 1
			link.position = link_local[li] if li < link_local.size() else Vector3.ZERO
		cur.add_child(link)
		var sub: Vector3 = subs[i] if i < subs.size() else Vector3.ZERO
		add_voxel(link, Vector3.ZERO, link_size[i] as Vector3, mat, sub)
		cur = link


func _stamp_pelvic_streamer_chain(
		parent: Node3D,
		root_pos: Vector3,
		v: float,
		side: float,
		mat_streamer: Material,
		name_prefix: String,
) -> void:
	if parent == null or mat_streamer == null or v <= 0.0:
		return
	var qs: float = v * QUARTER_STEP
	var link_local: Array = [
		Vector3(side * v * 0.02, -v * 0.22, v * 0.06),
		Vector3(side * v * 0.03, -v * 0.42, v * 0.10),
	]
	var link_size: Array = [
		Vector3(v * 0.09, v * 0.30, v * 0.05),
		Vector3(v * 0.07, v * 0.55, v * 0.04),
		Vector3(v * 0.05, v * 0.48, v * 0.035),
	]
	var subs: Array = [
		Vector3(side * qs * 0.12, -qs * 0.08, qs * 0.06),
		Vector3(side * qs * 0.1, -qs * 0.14, qs * 0.1),
		Vector3(side * qs * 0.06, -qs * 0.2, qs * 0.14),
	]
	_stamp_static_link_chain(parent, root_pos, link_local, link_size, mat_streamer, name_prefix, subs)


func stamp_angel_pelvic_streamers(
		pelvic_left: Node3D,
		pelvic_right: Node3D,
		v: float,
		species: String,
		maturity: int,
		mat_streamer: Material,
) -> void:
	if mat_streamer == null or v <= 0.0 or not species_wants_angel_pelvic_streamers(species, maturity):
		return
	var root := Vector3(0.0, -v * 0.2, v * 0.08)
	_stamp_pelvic_streamer_chain(pelvic_right, root, v, 1.0, mat_streamer, "Streamer")
	_stamp_pelvic_streamer_chain(pelvic_left, root, v, -1.0, mat_streamer, "Streamer")


static func species_wants_gourami_feelers(species: String) -> bool:
	return species.to_lower().contains("gourami")


func stamp_gourami_pelvic_feelers(
		pelvic_left: Node3D,
		pelvic_right: Node3D,
		v: float,
		species: String,
		mat_feeler: Material,
) -> void:
	if mat_feeler == null or v <= 0.0 or not species_wants_gourami_feelers(species):
		return
	var qs: float = v * QUARTER_STEP
	var root := Vector3(0.0, -v * 0.14, v * 0.02)
	var link_local: Array = [
		Vector3(0.0, -v * 0.38, v * 0.12),
		Vector3(0.0, -v * 0.34, v * 0.16),
		Vector3(0.0, -v * 0.28, v * 0.14),
	]
	var link_size: Array = [
		Vector3(v * 0.035, v * 0.42, v * 0.045),
		Vector3(v * 0.03, v * 0.5, v * 0.038),
		Vector3(v * 0.028, v * 0.46, v * 0.032),
		Vector3(v * 0.024, v * 0.38, v * 0.028),
	]
	var tip_sub := Vector3(0.0, -qs * 0.22, qs * 0.18)
	var subs: Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, tip_sub]
	for pivot in [pelvic_right, pelvic_left]:
		if pivot == null:
			continue
		_stamp_static_link_chain(pivot, root, link_local, link_size, mat_feeler, "Feeler", subs)


static func species_wants_hatchet_keel(species: String) -> bool:
	return species.to_lower().contains("hatchet")


func stamp_hatchet_deep_keel(
		body_mid: Node3D,
		v: float,
		seg_widths: Array[float],
		stage_body_depth: float,
		ventral_profile: float,
		species: String,
		mat_keel: Material,
) -> void:
	if body_mid == null or mat_keel == null or v <= 0.0:
		return
	if not species_wants_hatchet_keel(species):
		return
	var hull_qs: float = v * QUARTER_STEP
	var hull_hs: float = v * HALF_STEP
	var chest_n: int = clampi(seg_widths.size(), 1, 3)
	for i in chest_n:
		var bw: float = seg_widths[i]
		var bz: float = float(i) * v
		var belly_drop: float = v * bw * 0.62 * stage_body_depth * ventral_profile
		var keel_y: float = -belly_drop
		var keel_h: float = v * (0.22 + 0.06 * float(i)) * stage_body_depth
		add_voxel(body_mid,
			Vector3(0.0, keel_y, bz),
			Vector3(v * 0.14 * bw, keel_h, v * 0.68),
			mat_keel,
			Vector3(0.0, -hull_hs * 0.48, hull_qs * 0.16))
		for x_side in [-1.0, 1.0]:
			add_voxel(body_mid,
				Vector3(x_side * v * 0.18 * bw, keel_y - v * 0.06 * stage_body_depth, bz),
				Vector3(v * 0.06, v * 0.18 * stage_body_depth, v * 0.52),
				mat_keel,
				Vector3(x_side * hull_qs * 0.32, -hull_qs * 0.52, hull_qs * 0.1))


static func species_wants_schnauzenorgan(species: String) -> bool:
	var sp: String = species.to_lower()
	return sp.contains("elephantnose") or sp.contains("elephant_nose") or sp == "elephant"


func stamp_elephantnose_schnauzenorgan(
		head: Node3D,
		v: float,
		hp: float,
		species: String,
		mat_trunk: Material,
) -> void:
	if head == null or mat_trunk == null or v <= 0.0:
		return
	if not species_wants_schnauzenorgan(species):
		return
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	var root := Vector3(0.0, -v * 0.2 * hp, -v * 2.88)
	var link_local: Array = [
		Vector3(0.0, -v * 0.08 * hp, -v * 0.24),
		Vector3(0.0, -v * 0.05 * hp, -v * 0.36),
		Vector3(0.0, v * 0.05 * hp, -v * 0.4),
	]
	var link_size: Array = [
		Vector3(v * 0.22 * hp, v * 0.14 * hp, v * 0.28 * hp),
		Vector3(v * 0.18 * hp, v * 0.12 * hp, v * 0.34 * hp),
		Vector3(v * 0.14 * hp, v * 0.1 * hp, v * 0.32 * hp),
		Vector3(v * 0.11 * hp, v * 0.08 * hp, v * 0.26 * hp),
	]
	var subs: Array = [
		Vector3(0.0, -qs * 0.12, -hs * 0.28),
		Vector3(0.0, -qs * 0.08, -qs * 0.42),
		Vector3(0.0, qs * 0.1, -qs * 0.38),
		Vector3(0.0, qs * 0.14, -qs * 0.28),
	]
	_stamp_static_link_chain(head, root, link_local, link_size, mat_trunk, "Barbel", subs)


func stamp_betta_pelvic_streamers(
		pelvic_left: Node3D,
		pelvic_right: Node3D,
		v: float,
		species: String,
		finnage: float,
		mat_streamer: Material,
) -> void:
	if mat_streamer == null or v <= 0.0 or not species.to_lower().contains("betta"):
		return
	var fn: float = maxf(finnage, 1.0)
	var qs: float = v * QUARTER_STEP
	var root := Vector3(0.0, -v * 0.16, v * 0.04)
	var link_local: Array = [
		Vector3(0.0, -v * 0.28 * fn, v * 0.08),
		Vector3(0.0, -v * 0.32 * fn, v * 0.12),
		Vector3(0.0, -v * 0.26 * fn, v * 0.1),
	]
	var link_size: Array = [
		Vector3(v * 0.1, v * 0.34 * fn, v * 0.06),
		Vector3(v * 0.08, v * 0.42 * fn, v * 0.05),
		Vector3(v * 0.07, v * 0.5 * fn, v * 0.045),
		Vector3(v * 0.055, v * 0.44 * fn, v * 0.04),
	]
	for pivot in [pelvic_right, pelvic_left]:
		if pivot == null:
			continue
		var side: float = 1.0 if String(pivot.name).contains("R") else -1.0
		var subs: Array = [
			Vector3(side * qs * 0.1, -qs * 0.06, qs * 0.04),
			Vector3(side * qs * 0.08, -qs * 0.1, qs * 0.08),
			Vector3(side * qs * 0.06, -qs * 0.14, qs * 0.12),
			Vector3(side * qs * 0.04, -qs * 0.18, qs * 0.16),
		]
		_stamp_static_link_chain(pivot, root, link_local, link_size, mat_streamer, "Streamer", subs)


static func species_wants_shark_dorsal(species: String) -> bool:
	var sp: String = species.to_lower()
	return sp.contains("rainbow_shark") or sp.contains("red_tail_shark") or (
		sp.contains("shark") and not sp.contains("whale"))


func stamp_shark_triangular_dorsal(
		dorsal_pivot: Node3D,
		v: float,
		dorsal_height_factor: float,
		species: String,
		mat_fin: Material,
		mat_fin_edge: Material = null,
) -> void:
	if dorsal_pivot == null or mat_fin == null or v <= 0.0:
		return
	if not species_wants_shark_dorsal(species):
		return
	var dh: float = maxf(dorsal_height_factor, 1.25)
	var edge_mat: Material = mat_fin_edge if mat_fin_edge != null else mat_fin
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	add_voxel(dorsal_pivot,
		Vector3(0.0, v * 0.18 * dh, v * 0.12),
		Vector3(v * 0.16, v * 0.22 * dh, v * 0.36),
		mat_fin,
		Vector3(0.0, hs * 0.12, qs * 0.08))
	add_voxel(dorsal_pivot,
		Vector3(0.0, v * 0.52 * dh, v * 0.04),
		Vector3(v * 0.12, v * 0.38 * dh, v * 0.28),
		mat_fin,
		Vector3(0.0, hs * 0.18, -qs * 0.06))
	add_voxel(dorsal_pivot,
		Vector3(0.0, v * 1.02 * dh, -v * 0.08),
		Vector3(v * 0.07, v * 0.24 * dh, v * 0.2),
		edge_mat,
		Vector3(0.0, qs * 0.2, -qs * 0.14))
	add_voxel(dorsal_pivot,
		Vector3(0.0, v * 0.36 * dh, v * 0.22),
		Vector3(v * 0.09, v * 0.12 * dh, v * 0.32),
		mat_fin,
		Vector3(0.0, -qs * 0.1, qs * 0.22))


static func species_wants_nuchal_hump(species: String, sex: int, maturity: int) -> bool:
	if maturity < 2 or sex != 0:
		return false
	var sp: String = species.to_lower()
	return sp.contains("flowerhorn") or sp.contains("frontosa") or sp.contains("severum") \
		or sp.contains("discus") or sp.contains("cichlid")


func stamp_nuchal_hump(
		head: Node3D,
		v: float,
		hp: float,
		species: String,
		sex: int,
		maturity: int,
		nuchal_strength: float,
		mat_hump: Material,
		mat_body: Material,
) -> void:
	if head == null or v <= 0.0 or nuchal_strength <= 0.05:
		return
	if mat_hump == null and mat_body == null:
		return
	if not species_wants_nuchal_hump(species, sex, maturity):
		return
	var hump: float = clampf(nuchal_strength, 0.0, 1.6)
	var crest_mat: Material = mat_hump if mat_hump != null else mat_body
	var body_mat: Material = mat_body if mat_body != null else mat_hump
	var qs: float = v * QUARTER_STEP
	add_voxel(head,
		Vector3(0.0, v * (0.7 + 0.5 * hump) * hp, -2.55 * v),
		Vector3(v * 0.55 * hp, v * (0.4 + 0.6 * hump) * hp, v * 0.85 * hp),
		crest_mat,
		Vector3(0.0, qs * 0.22, -qs * 0.08))
	add_voxel(head,
		Vector3(0.0, v * (0.55 + 0.45 * hump) * hp, -2.95 * v),
		Vector3(v * 0.4 * hp, v * (0.3 + 0.45 * hump) * hp, v * 0.5 * hp),
		body_mat,
		Vector3(0.0, qs * 0.14, -qs * 0.12))


static func _species_body_depth_dimorphic(species: String) -> bool:
	var sp: String = species.to_lower()
	if sp.contains("guppy") or sp.contains("molly") or sp.contains("platy") \
			or sp.contains("endler") or sp.contains("swordtail"):
		return true
	if sp.contains("betta") or sp.contains("gourami"):
		return true
	if sp.contains("flowerhorn") or sp.contains("frontosa") or sp.contains("severum") \
			or sp.contains("discus") or sp.contains("cichlid") or sp.contains("ram") \
			or sp.contains("krib") or sp.contains("peacock") or sp.contains("angelfish"):
		return true
	return false


static func _female_belly_depth_mul(species: String) -> float:
	var sp: String = species.to_lower()
	if sp.contains("guppy") or sp.contains("endler") or sp.contains("molly") or sp.contains("platy"):
		return 1.12
	if sp.contains("betta") or sp.contains("gourami"):
		return 1.10
	if sp.contains("flowerhorn") or sp.contains("frontosa") or sp.contains("discus"):
		return 1.11
	if sp.contains("severum") or sp.contains("cichlid") or sp.contains("ram") \
			or sp.contains("krib") or sp.contains("peacock"):
		return 1.09
	if sp.contains("angelfish") or sp.contains("swordtail"):
		return 1.08
	var h: int = sp.hash() & 0x7FFFFFFF
	return lerpf(1.08, 1.14, float(h % 7) / 6.0)


static func dimorphic_body_depth_factor(species: String, sex: int, base_depth: float) -> float:
	if sex != 1 or not _species_body_depth_dimorphic(species):
		return base_depth
	if base_depth <= 0.0 or not is_finite(base_depth):
		return base_depth
	return base_depth * _female_belly_depth_mul(species)


func stamp_lateral_line(
		body_mid: Node3D,
		v: float,
		seg_widths: Array[float],
		stage_body_depth: float,
		mat_line: Material,
		mat_pore: Material = null,
) -> void:
	if body_mid == null or mat_line == null or v <= 0.0 or seg_widths.is_empty():
		return
	var pore_mat: Material = mat_pore if mat_pore != null else mat_line
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	for i in seg_widths.size():
		var bw: float = seg_widths[i]
		var bz: float = float(i) * v
		var line_y: float = v * 0.02 * stage_body_depth - float(i) * v * 0.035
		for x_side in [-1.0, 1.0]:
			add_voxel(body_mid,
				Vector3(x_side * v * 0.52 * bw, line_y, bz),
				Vector3(v * 0.06, v * 0.11 * stage_body_depth, v * 0.88),
				mat_line,
				Vector3(x_side * hs * 0.18, -qs * 0.08, qs * 0.06))
			if i % 2 == 0:
				add_voxel(body_mid,
					Vector3(x_side * v * 0.54 * bw, line_y, bz + v * 0.22),
					Vector3(v * 0.045, v * 0.06 * stage_body_depth, v * 0.12),
					pore_mat,
					Vector3(x_side * qs * 0.22, 0.0, qs * 0.1))


static func species_wants_flattened_disc(species: String) -> bool:
	var sp: String = species.to_lower()
	if sp.contains("hillstream"):
		return true
	if sp.contains("pleco") or sp.contains("otocinclus") or sp == "oto":
		return true
	if sp.contains("garra") or sp.contains("mudsifter"):
		return true
	if sp.contains("loach"):
		return sp.contains("hill") or sp.contains("stream") or sp.contains("butterfly")
	return false


static func flattened_disc_scale(species: String) -> Vector3:
	if not species_wants_flattened_disc(species):
		return Vector3.ONE
	var sp: String = species.to_lower()
	var lat: float = 1.46
	var vert: float = 0.70
	var along: float = 1.0
	if sp.contains("hillstream"):
		lat = 1.58
		vert = 0.62
		along = 1.05
	elif sp.contains("pleco"):
		lat = 1.44
		vert = 0.72
		along = 1.08
	elif sp.contains("otocinclus") or sp == "oto":
		lat = 1.30
		vert = 0.78
		along = 0.96
	elif sp.contains("garra"):
		lat = 1.38
		vert = 0.68
		along = 1.02
	elif sp.contains("loach"):
		lat = 1.52
		vert = 0.64
		along = 1.04
	return Vector3(lat, vert, along)


static func species_wants_sucker_disc(species: String) -> bool:
	var sp: String = species.to_lower()
	if sp.contains("pleco"):
		return true
	if sp.contains("otocinclus") or sp == "oto":
		return true
	if sp.contains("garra"):
		return true
	return false


func stamp_sucker_disc(
		head: Node3D,
		v: float,
		hp: float,
		ventral_profile: float,
		species: String,
		mat_disc: Material,
		mat_rim: Material = null,
) -> void:
	if head == null or mat_disc == null or v <= 0.0:
		return
	if not species_wants_sucker_disc(species):
		return
	var rim_mat: Material = mat_rim if mat_rim != null else mat_disc
	var vp: float = maxf(ventral_profile, 0.85)
	var hs: float = v * HALF_STEP
	var qs: float = v * QUARTER_STEP
	var disc_y: float = -v * 0.36 * hp * vp
	var disc_z: float = -2.68 * v
	add_voxel(head,
		Vector3(0.0, disc_y, disc_z),
		Vector3(v * 0.78 * hp, v * 0.11, v * 0.62 * hp),
		mat_disc,
		Vector3(0.0, -qs * 0.22, -qs * 0.08))
	add_voxel(head,
		Vector3(0.0, disc_y - v * 0.05 * hp, disc_z + v * 0.06),
		Vector3(v * 0.56 * hp, v * 0.08, v * 0.46 * hp),
		rim_mat,
		Vector3(0.0, -hs * 0.18, qs * 0.12))
	for x_side in [-1.0, 1.0]:
		add_voxel(head,
			Vector3(x_side * v * 0.34 * hp, disc_y - v * 0.02 * hp, disc_z),
			Vector3(v * 0.14 * hp, v * 0.06, v * 0.38 * hp),
			rim_mat,
			Vector3(x_side * qs * 0.18, -qs * 0.14, 0.0))


static func gravid_belly_scale(pregnancy_frac: float) -> Vector3:
	var t: float = clampf(pregnancy_frac, 0.0, 1.0)
	if t <= 0.05:
		return Vector3.ONE
	var curve: float = smoothstep(0.05, 1.0, t)
	return Vector3(
		lerpf(1.0, 1.14, curve),
		lerpf(1.0, 1.30, curve),
		lerpf(1.0, 1.16, curve),
	)


func stamp_gravid_spot(
		body_mid: Node3D,
		v: float,
		seg_count: int,
		body_width_factor: float,
		ventral_profile: float,
		pregnancy_frac: float,
		sex: int,
		is_livebearer: bool,
		has_gravid_mark: bool,
		mat_spot: Material,
) -> void:
	if body_mid == null or mat_spot == null or v <= 0.0 or seg_count < 1:
		return
	if not is_livebearer or sex != 1 or not has_gravid_mark:
		return
	if pregnancy_frac <= 0.05:
		return
	var t: float = smoothstep(0.05, 1.0, clampf(pregnancy_frac, 0.0, 1.0))
	var bw: float = maxf(body_width_factor, 0.85)
	var vp: float = maxf(ventral_profile, 0.85)
	var gz: float = float(maxi(1, seg_count - 1)) * v * 0.72
	var spot_y: float = -v * lerpf(0.22, 0.30, t) * vp
	var qs: float = v * QUARTER_STEP
	for x_side in [-1.0, 1.0]:
		add_voxel(body_mid,
			Vector3(x_side * v * 0.50 * bw, spot_y, gz),
			Vector3(v * lerpf(0.09, 0.12, t), v * lerpf(0.26, 0.34, t), v * 0.40),
			mat_spot,
			Vector3(x_side * qs * 0.16, -qs * 0.12, qs * 0.08))
	add_voxel(body_mid,
		Vector3(0.0, spot_y - v * 0.04 * vp, gz + v * 0.08),
		Vector3(v * 0.08, v * 0.14, v * 0.22),
		mat_spot,
		Vector3(0.0, -qs * 0.1, qs * 0.14))


# seg_t is 0 at the snout shoulder and 1 at the peduncle; sag droops the mid-back.
static func elder_spine_sag_offset(age_frac: float, seg_t: float) -> float:
	if age_frac < 0.80:
		return 0.0
	var elder: float = clampf((age_frac - 0.80) / 0.20, 0.0, 1.0)
	var along: float = clampf(seg_t, 0.0, 1.0)
	return -elder * sin(along * PI) * 0.10


func stamp_elder_fin_fray(
		tail_pivot: Node3D,
		dorsal_pivot: Node3D,
		anal_pivot: Node3D,
		v: float,
		age_frac: float,
		fin_length: float,
		dorsal_height_factor: float,
		mat_fin_edge: Material,
		mat_fray_gap: Material,
) -> void:
	if v <= 0.0 or age_frac < 0.80:
		return
	if mat_fin_edge == null or mat_fray_gap == null:
		return
	var elder: float = clampf((age_frac - 0.80) / 0.20, 0.0, 1.0)
	if elder <= 0.02:
		return
	var fl: float = maxf(fin_length, 1.0)
	var dh: float = maxf(dorsal_height_factor, 1.0)
	var qs: float = v * QUARTER_STEP
	var fray_n: int = clampi(2 + int(elder * 3.0), 2, 5)
	if tail_pivot != null:
		var tail_samples: Array = []
		for i in fray_n:
			var t: float = float(i) / float(maxi(1, fray_n - 1))
			var fork_y: float = lerpf(0.68, 1.22, t) * fl
			var fork_z: float = lerpf(0.95, 1.42, t) * fl
			for y_sign in [-1.0, 1.0]:
				tail_samples.append({
					"pos": Vector3(0.0, y_sign * v * fork_y, v * fork_z),
					"size": Vector3(v * 0.07, v * 0.12, v * 0.24),
					"gap_y": y_sign * 0.16 * elder,
				})
		_stamp_crowntail_edge_alternate(tail_pivot, tail_samples, mat_fin_edge, mat_fray_gap, qs)
	if dorsal_pivot != null:
		var dorsal_samples: Array = []
		for i in fray_n:
			var t: float = float(i) / float(maxi(1, fray_n - 1))
			dorsal_samples.append({
				"pos": Vector3(0.0, v * lerpf(0.48, 1.05, t) * dh, v * lerpf(0.28, 0.86, t)),
				"size": Vector3(v * 0.07, v * 0.11, v * 0.18),
				"gap_y": 0.12 * elder,
			})
		_stamp_crowntail_edge_alternate(dorsal_pivot, dorsal_samples, mat_fin_edge, mat_fray_gap, qs)
	if anal_pivot != null and elder > 0.35:
		var anal_samples: Array = []
		for i in mini(fray_n, 3):
			var t: float = float(i) / 2.0
			anal_samples.append({
				"pos": Vector3(0.0, -v * lerpf(0.36, 0.92, t), v * lerpf(0.26, 0.78, t)),
				"size": Vector3(v * 0.07, v * 0.10, v * 0.16),
				"gap_y": -0.1 * elder,
			})
		_stamp_crowntail_edge_alternate(anal_pivot, anal_samples, mat_fin_edge, mat_fray_gap, qs)


static func species_wants_teeth_or_beak(species: String) -> String:
	var sp: String = species.to_lower()
	if sp.contains("pea_puffer") or sp.contains("pea_puff"):
		return "beak"
	if sp.contains("puffer"):
		return "beak"
	if sp.contains("snakehead") or sp.contains("pike") or sp.contains("oscar"):
		return "teeth"
	if sp.contains("cichlid") or sp.contains("flowerhorn") or sp.contains("frontosa") \
			or sp.contains("severum") or sp.contains("discus") or sp.contains("firemouth") \
			or sp.contains("convict") or sp.contains("jaguar") or sp.contains("wolf") \
			or sp.contains("ram") or sp.contains("krib") or sp.contains("peacock"):
		return "teeth"
	if sp.contains("arowana") or sp.contains("barracuda"):
		return "teeth"
	if sp.contains("gar") and not sp.contains("garra"):
		return "teeth"
	return ""


func stamp_mouth_dentition(
		head: Node3D,
		jaw: Node3D,
		v: float,
		hp: float,
		mouth_y: float,
		species: String,
		mat_teeth: Material,
		mat_beak: Material,
) -> void:
	if head == null or v <= 0.0:
		return
	var kind: String = species_wants_teeth_or_beak(species)
	if kind.is_empty():
		return
	var qs: float = v * QUARTER_STEP
	var hs: float = v * HALF_STEP
	if kind == "beak":
		if mat_beak == null:
			return
		var beak_y: float = mouth_y + v * 0.02 * hp
		var beak_z: float = -2.92 * v
		add_voxel(head,
			Vector3(0.0, beak_y, beak_z),
			Vector3(v * 0.26 * hp, v * 0.10 * hp, v * 0.14 * hp),
			mat_beak,
			Vector3(0.0, qs * 0.22, -qs * 0.18))
		add_voxel(head,
			Vector3(0.0, beak_y - v * 0.08 * hp, beak_z - v * 0.04),
			Vector3(v * 0.22 * hp, v * 0.08 * hp, v * 0.12 * hp),
			mat_beak,
			Vector3(0.0, -qs * 0.12, -qs * 0.14))
		return
	if mat_teeth == null:
		return
	var cavity_y: float = mouth_y * 0.28
	var cavity_z: float = -2.80 * v
	for i in 4:
		var t: float = (float(i) + 0.5) / 4.0
		add_voxel(head,
			Vector3(lerpf(-v * 0.12 * hp, v * 0.12 * hp, t), cavity_y, cavity_z),
			Vector3(v * 0.035 * hp, v * 0.05 * hp, v * 0.06 * hp),
			mat_teeth,
			Vector3(0.0, qs * 0.08, qs * 0.06))
	if jaw != null:
		add_voxel(jaw,
			Vector3(0.0, -v * 0.02 * hp, -v * 0.08),
			Vector3(v * 0.30 * hp, v * 0.05 * hp, v * 0.14 * hp),
			mat_teeth,
			Vector3(0.0, -hs * 0.1, qs * 0.12))


static func species_wants_pleco_ridges(species: String) -> bool:
	return species.to_lower().contains("pleco")


func stamp_pleco_dorsal_ridges(
		body_mid: Node3D,
		eye_left: Node3D,
		eye_right: Node3D,
		v: float,
		seg_widths: Array[float],
		species: String,
		mat_ridge: Material,
		mat_omega: Material,
) -> void:
	if v <= 0.0 or not species_wants_pleco_ridges(species):
		return
	if mat_ridge == null:
		return
	if body_mid == null:
		return
	var qs: float = v * QUARTER_STEP
	var hs: float = v * HALF_STEP
	for i in seg_widths.size():
		var bw: float = seg_widths[i]
		var bz: float = float(i) * v
		var ridge_h: float = v * (0.10 + 0.03 * sin(float(i) * 1.7))
		add_voxel(body_mid,
			Vector3(0.0, v * bw * 0.56, bz),
			Vector3(v * 0.10 * bw, ridge_h, v * 0.62),
			mat_ridge,
			Vector3(0.0, hs * 0.24, qs * 0.1))
	if mat_omega != null:
		for eye_pivot in [eye_left, eye_right]:
			if eye_pivot == null:
				continue
			var side: float = 1.0 if eye_pivot == eye_right else -1.0
			var ring_r: float = v * 0.34
			for arc_i in 3:
				var ang: float = side * lerpf(0.85, 2.35, float(arc_i) / 2.0)
				add_voxel(eye_pivot,
					Vector3(cos(ang) * ring_r * 0.55, sin(ang) * ring_r * 0.42, v * 0.12),
					Vector3(v * 0.07, v * 0.07, v * 0.08),
					mat_omega,
					Vector3(0.0, qs * 0.12, qs * 0.08))
			add_voxel(eye_pivot,
				Vector3(side * v * 0.20, -v * 0.10, v * 0.14),
				Vector3(v * 0.06, v * 0.05, v * 0.07),
				mat_omega,
				Vector3(side * qs * 0.1, -qs * 0.08, qs * 0.06))
