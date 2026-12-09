extends RefCounted
class_name StoneForm

# Procedural stone voxel clusters (VISUAL_TRUTH_500 #018).
#
# Returns pure box specs for a caller (world.gd) to voxelise — like
# DriftwoodForm.limbs, but for hardscape rocks. `form_detail` 0 keeps the
# legacy single box; 1+ builds a deterministic multi-box composite with
# half-voxel chipping (#009). Per-kind silhouette character is filled in by
# §06 items; this scaffold wires the six `stone_kinds.gd` IDs.

const StoneKinds := preload("res://scripts/stone_kinds.gd")

# VISUAL_TRUTH_500 #203 — curated wood + stone pairings per layout biotope.
const BIOTOPE_PAIRINGS: Dictionary = {
	"jungle": {"wood": "spider", "stone": "river"},
	"blackwater": {"wood": "log", "stone": "none"},
	"iwagumi": {"wood": "none", "stone": "grey_ridge"},
	"nature": {"wood": "branch", "stone": "river"},
	"cichlid": {"wood": "stump", "stone": "lava"},
	"reef": {"wood": "none", "stone": "lava"},
	"walstad": {"wood": "branch", "stone": "none"},
}

const _DEFAULT_BIOTOPE_PAIRING: Dictionary = {"wood": "log", "stone": "grey_ridge"}

# VISUAL_TRUTH_500 #207 — per-object cell budgets by form_detail tier.
const FORM_BUDGETS: Dictionary = {
	"stone_cluster": {0: 1, 1: 18, 2: 48},
}
const MAX_CELLS_BY_DETAIL: Dictionary = FORM_BUDGETS["stone_cluster"]
const MAX_CELLS_PER_STONE: int = 48
const HALF_VOXEL: float = 0.5
const QUARTER_VOXEL: float = 0.25
const FLAT_TOP_MAX_ASPECT: float = 0.52
# VISUAL_TRUTH_500 #186 — clip/bury the bottom row so stones sit in the bed.
const BASE_BURY_FRAC: float = 0.12


static func base_bury_offset(size_y: float) -> float:
	return -BASE_BURY_FRAC * maxf(size_y, 0.0)


static func bury_cluster_offset(offset: Vector3, parent_size_y: float) -> Vector3:
	return offset + Vector3(0.0, base_bury_offset(parent_size_y), 0.0)


# VISUAL_TRUTH_500 #201 — stone size tiers per hardscape layout style.
const SIZE_CLASSES_BY_LAYOUT: Dictionary = {
	"boulder_field": [
		{"id": "anchor", "weight": 0.9, "size_mul": 1.38},
		{"id": "mid", "weight": 1.35, "size_mul": 0.94},
		{"id": "scatter", "weight": 2.4, "size_mul": 0.36},
	],
	"live_rock": [
		{"id": "anchor", "weight": 1.0, "size_mul": 1.42},
		{"id": "mid", "weight": 1.25, "size_mul": 0.86},
		{"id": "scatter", "weight": 2.0, "size_mul": 0.32},
	],
	"predator_corners": [
		{"id": "anchor", "weight": 1.0, "size_mul": 1.22},
		{"id": "mid", "weight": 0.8, "size_mul": 0.78},
	],
}

const _DEFAULT_LAYOUT_SIZE_CLASSES: Array = [
	{"id": "mid", "weight": 1.0, "size_mul": 1.0},
]


static func size_classes_for_layout(layout: String) -> Array:
	var key: String = layout.strip_edges().to_lower()
	if SIZE_CLASSES_BY_LAYOUT.has(key):
		var listed: Array = SIZE_CLASSES_BY_LAYOUT[key]
		return listed.duplicate(true)
	return _DEFAULT_LAYOUT_SIZE_CLASSES.duplicate(true)


static func max_cells_for_detail(form_detail: int) -> int:
	var tier: int = clampi(form_detail, 0, 2)
	return int(MAX_CELLS_BY_DETAIL.get(tier, MAX_CELLS_PER_STONE))


static func biotope_pairing(biotope_id: String) -> Dictionary:
	var key: String = biotope_id.strip_edges().to_lower()
	if BIOTOPE_PAIRINGS.has(key):
		return (BIOTOPE_PAIRINGS[key] as Dictionary).duplicate()
	return _DEFAULT_BIOTOPE_PAIRING.duplicate()


static func generate_cluster(kind: String, size: Vector3, seed_val: int,
		form_detail: int = 2) -> Array[Dictionary]:
	return build_cluster(kind, size, seed_val, form_detail)["cells"]


# Cluster geometry plus metadata (#205 flat tops for idle surface pickers).
static func build_cluster(kind: String, size: Vector3, seed_val: int,
		form_detail: int = 2) -> Dictionary:
	if form_detail <= 0:
		var legacy: Array[Dictionary] = _legacy_potato(size)
		return {"cells": legacy, "flat_tops": extract_flat_tops(legacy)}
	var resolved: String = _resolve_kind(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var shaped: Vector3 = StoneKinds.apply_shape(resolved, size)
	var detail: int = clampi(form_detail, 1, 2)
	var cap: int = max_cells_for_detail(detail)
	var out: Array[Dictionary] = []
	match resolved:
		"grey_ridge":
			_build_grey_ridge(out, rng, shaped, cap)
		"dragon":
			_build_dragon(out, rng, shaped, cap)
		"river":
			_build_river(out, rng, shaped, cap)
		"slate":
			_build_slate(out, rng, shaped, cap)
		"lava":
			_build_lava(out, rng, shaped, cap)
		"sandstone":
			_build_sandstone(out, rng, shaped, cap)
		_:
			_build_grey_ridge(out, rng, shaped, cap)
	_clamp_cells_to_budget(out, cap)
	return {"cells": out, "flat_tops": extract_flat_tops(out)}


# VISUAL_TRUTH_500 #208 — one tank, one geology (kind + vein + strata from seed).
static func tank_geology(tank_seed: int) -> Dictionary:
	var ts: float = float(tank_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = tank_seed ^ 0x5A170E0F
	var kinds: Array = StoneKinds.KINDS.keys()
	kinds.sort()
	var kind: String = str(kinds[rng.randi() % kinds.size()])
	var yaw: float = ts * 0.093 + 0.31
	var strata := Vector3(sin(ts * 0.13) * 0.28, 0.0, cos(ts * 0.17) * 0.22)
	return {
		"kind": kind,
		"strata_angle": strata,
		"vein_dir": Vector3(cos(yaw), 0.12, sin(yaw)).normalized(),
		"grain_y": yaw,
	}


# Shared geology for one tank (#208): vein/strata from seed; kind from layout unless mixed.
static func family_params(tank_seed: int, kind: String) -> Dictionary:
	var geo: Dictionary = tank_geology(tank_seed)
	geo["kind"] = _resolve_kind(kind)
	return geo


# VISUAL_TRUTH_500 #179 — smooth worn river stone mesh (tier 0 stays box voxels).
static func river_round_mesh(size: Vector3, form_detail: int) -> ArrayMesh:
	if form_detail < 1:
		return null
	var shaped: Vector3 = StoneKinds.apply_shape("river", size)
	var radii: Vector3 = shaped * 0.5
	var stacks: int = 6 if form_detail < 2 else 8
	var slices: int = 10 if form_detail < 2 else 12
	return FormMesh.superellipsoid(radii, 2.35, 2.15, stacks, slices)


# VISUAL_TRUTH_500 #184 — parent boulder + 2–5 same-kind satellites, shared grain.
static func generate_family_cluster(
		rng: RandomNumberGenerator,
		kind: String,
		parent_size: Vector3,
		form_detail: int,
		tank_seed: int,
	) -> Array:
	var resolved: String = _resolve_kind(kind)
	var geo: Dictionary = family_params(tank_seed, resolved)
	var grain_y: float = float(geo["grain_y"])
	var strata: Vector3 = geo["strata_angle"]
	var vein_dir: Vector3 = geo["vein_dir"]
	var detail: int = clampi(form_detail, 0, 2)
	var out: Array = []
	var parent_seed: int = int(rng.randi())
	var parent_pack: Dictionary = build_cluster(resolved, parent_size, parent_seed, detail)
	out.append({
		"role": "parent",
		"kind": resolved,
		"offset": Vector3.ZERO,
		"size": parent_size,
		"seed": parent_seed,
		"grain_y": grain_y,
		"strata_angle": strata,
		"vein_dir": vein_dir,
		"cells": parent_pack["cells"],
		"flat_tops": parent_pack["flat_tops"],
	})
	var sat_n: int = rng.randi_range(2, 5)
	for i in sat_n:
		var ang: float = TAU * float(i) / float(sat_n) + rng.randf_range(-0.22, 0.22)
		var reach: float = parent_size.x * rng.randf_range(0.52, 0.92)
		var sat_size: Vector3 = parent_size * rng.randf_range(0.26, 0.46)
		sat_size.y *= rng.randf_range(0.82, 1.0)
		var off := Vector3(
			cos(ang) * reach,
			rng.randf_range(-0.05, 0.04) * parent_size.y,
			sin(ang) * reach)
		var sat_seed: int = int(rng.randi()) ^ (i * 0x9E37)
		var sat_pack: Dictionary = build_cluster(resolved, sat_size, sat_seed, detail)
		out.append({
			"role": "satellite",
			"kind": resolved,
			"offset": off,
			"size": sat_size,
			"seed": sat_seed,
			"grain_y": grain_y,
			"strata_angle": strata,
			"vein_dir": vein_dir,
			"cells": sat_pack["cells"],
			"flat_tops": sat_pack["flat_tops"],
		})
	return out


# VISUAL_TRUTH_500 #197 — two pillars + keystone contact block (touching, flattened).
static func generate_arch_with_keystone(
		rng: RandomNumberGenerator,
		span: float,
		height: float,
		kind: String,
		form_detail: int,
	) -> Array:
	var resolved: String = _resolve_kind(kind)
	var detail: int = clampi(form_detail, 0, 2)
	var cap: int = max_cells_for_detail(maxi(detail, 1))
	var out: Array[Dictionary] = []
	span = maxf(span, 0.4)
	height = maxf(height, 0.25)
	var pillar_w: float = span * 0.2
	var pillar_d: float = span * 0.16
	var base_y: float = -height * 0.42
	var pillar_h: float = height * 0.88
	var left_x: float = -span * 0.5 + pillar_w * 0.5
	var right_x: float = span * 0.5 - pillar_w * 0.5
	_push(out, Vector3(left_x, base_y + pillar_h * 0.5, 0.0),
		Vector3(pillar_w, pillar_h, pillar_d), rng.randf_range(-0.05, 0.05), "pillar", cap)
	_push(out, Vector3(right_x, base_y + pillar_h * 0.5, 0.0),
		Vector3(pillar_w, pillar_h, pillar_d), rng.randf_range(-0.05, 0.05), "pillar", cap)
	var contact_y: float = base_y + pillar_h - QUARTER_VOXEL
	var cap_h: float = maxf(height * 0.07, QUARTER_VOXEL * 2.0)
	_push_flat(out, Vector3(left_x, contact_y, 0.0),
		Vector3(pillar_w * 0.94, cap_h * 0.85, pillar_d * 0.94), 0.0, "pillar_cap", cap, true)
	_push_flat(out, Vector3(right_x, contact_y, 0.0),
		Vector3(pillar_w * 0.94, cap_h * 0.85, pillar_d * 0.94), 0.0, "pillar_cap", cap, true)
	var gap_inner: float = right_x - left_x - pillar_w * 0.94
	var key_w: float = gap_inner + pillar_w * 0.42
	var key_h: float = maxf(height * 0.13, cap_h * 1.2)
	var key_y: float = contact_y + cap_h * 0.42 + key_h * 0.42
	_push_flat(out, Vector3(0.0, key_y, 0.0),
		Vector3(key_w, key_h * 0.76, pillar_d * 1.04), 0.0, "keystone", cap, true)
	if detail >= 2 and out.size() + 1 <= cap:
		_push(out, Vector3(0.0, key_y + key_h * 0.38, 0.0),
			Vector3(key_w * 0.52, key_h * 0.32, pillar_d * 0.72), 0.0, "keystone_crown", cap)
	if detail >= 2 and resolved != "river" and out.size() + 2 <= cap:
		_scatter_chips(out, rng, Vector3(left_x, base_y + pillar_h * 0.35, 0.0),
			Vector3(pillar_w, pillar_h * 0.35, pillar_d), 2, cap, "chip")
	_clamp_cells_to_budget(out, cap)
	return out


static func _legacy_potato(size: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(_spec(Vector3.ZERO, size, 0.0, "body"))
	return out


static func _resolve_kind(kind: String) -> String:
	if StoneKinds.KINDS.has(kind):
		return kind
	return "grey_ridge"


static func _detail_cap(form_detail: int) -> int:
	return max_cells_for_detail(form_detail)


static func _flat_top_center(offset: Vector3, scale: Vector3) -> Vector3:
	return offset + Vector3(0.0, scale.y * 0.5, 0.0)


static func _marks_flat_top(scale: Vector3, role: String) -> bool:
	if role in ["plate", "ledge", "ridge"]:
		return scale.y <= maxf(scale.x, scale.z) * FLAT_TOP_MAX_ASPECT
	return false


# VISUAL_TRUTH_500 #205 — honest horizontal surfaces for shrimp idle AI.
static func extract_flat_tops(cells: Array) -> Array[Vector3]:
	var tops: Array[Vector3] = []
	for cell_v in cells:
		if not (cell_v is Dictionary):
			continue
		var cell: Dictionary = cell_v
		var scale: Vector3 = cell.get("scale", Vector3.ZERO)
		if scale == Vector3.ZERO:
			continue
		var flagged: bool = bool(cell.get("flat_top", false))
		var role: String = String(cell.get("role", ""))
		if not flagged and not _marks_flat_top(scale, role):
			continue
		var offset: Vector3 = cell.get("offset", Vector3.ZERO)
		tops.append(_flat_top_center(offset, scale))
	return tops


static func _clamp_cells_to_budget(cells: Array[Dictionary], cap: int) -> void:
	if cells.size() <= cap:
		return
	cells.resize(cap)


static func _spec(offset: Vector3, scale: Vector3, rot_y: float, role: String,
		flat_top: bool = false) -> Dictionary:
	var spec := {"offset": offset, "scale": scale, "rot_y": rot_y, "role": role}
	if flat_top or _marks_flat_top(scale, role):
		spec["flat_top"] = true
	return spec


static func _push(out: Array[Dictionary], offset: Vector3, scale: Vector3,
		rot_y: float, role: String, cap: int) -> bool:
	if out.size() >= cap:
		return false
	out.append(_spec(offset, scale, rot_y, role))
	return true


static func _push_flat(out: Array[Dictionary], offset: Vector3, scale: Vector3,
		rot_y: float, role: String, cap: int, flat_top: bool) -> bool:
	if out.size() >= cap:
		return false
	out.append(_spec(offset, scale, rot_y, role, flat_top))
	return true


static func _chip_delta(rng: RandomNumberGenerator) -> Vector3:
	var d := Vector3.ZERO
	if rng.randf() < 0.7:
		d.x = HALF_VOXEL if rng.randi() % 2 == 0 else -HALF_VOXEL
	if rng.randf() < 0.45:
		d.y = QUARTER_VOXEL if rng.randi() % 2 == 0 else -QUARTER_VOXEL
	if rng.randf() < 0.7:
		d.z = HALF_VOXEL if rng.randi() % 2 == 0 else -HALF_VOXEL
	return d


# VISUAL_TRUTH_500 #182 — diagonal raised vein runs (single-cell steps).
static func _grey_ridge_vein_runs(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	var run_n: int = 2 if cap <= 18 else 3
	var yaw: float = rng.randf_range(0.0, TAU)
	var vein_plane := Vector3(cos(yaw), 0.32, sin(yaw)).normalized()
	for _r in run_n:
		if out.size() + 3 > cap:
			return
		var base_pt := Vector3(
			rng.randf_range(-shaped.x * 0.38, shaped.x * 0.38),
			rng.randf_range(shaped.y * 0.02, shaped.y * 0.62),
			rng.randf_range(-shaped.z * 0.38, shaped.z * 0.38))
		var steps: int = rng.randi_range(3, 5 if cap > 18 else 4)
		var rise: Vector3 = Vector3.UP * QUARTER_VOXEL + vein_plane * QUARTER_VOXEL
		for i in steps:
			if out.size() >= cap:
				return
			var off: Vector3 = base_pt \
				+ vein_plane * float(i) * HALF_VOXEL * 1.15 \
				+ rise
			var bump := shaped * Vector3(0.1, 0.08, 0.1)
			_push(out, off, bump, rng.randf_range(-0.1, 0.1), "vein", cap)


# VISUAL_TRUTH_500 #183 — optional bright calcite inlays on fracture planes.
static func _grey_ridge_calcite_inlays(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	if out.size() + 2 > cap or rng.randf() > 0.62:
		return
	var plane_n := Vector3(
		rng.randf_range(-0.75, 0.75),
		rng.randf_range(0.35, 0.85),
		rng.randf_range(-0.75, 0.75)).normalized()
	var anchor := Vector3(
		rng.randf_range(-shaped.x * 0.28, shaped.x * 0.28),
		rng.randf_range(-shaped.y * 0.08, shaped.y * 0.42),
		rng.randf_range(-shaped.z * 0.28, shaped.z * 0.28))
	var tang := plane_n.cross(Vector3.UP)
	if tang.length_squared() < 0.04:
		tang = plane_n.cross(Vector3.RIGHT)
	if tang.length_squared() < 0.04:
		tang = Vector3.FORWARD
	else:
		tang = tang.normalized()
	var inlay_steps: int = rng.randi_range(2, 4 if cap > 18 else 3)
	for i in inlay_steps:
		if out.size() >= cap:
			return
		var off: Vector3 = anchor + tang * float(i) * HALF_VOXEL * 0.95
		off += plane_n * QUARTER_VOXEL
		var thin := shaped * Vector3(0.09, 0.07, 0.09)
		_push(out, off, thin, rng.randf_range(-0.08, 0.08), "calcite", cap)


static func _scatter_chips(out: Array[Dictionary], rng: RandomNumberGenerator,
		centre: Vector3, base: Vector3, count: int, cap: int,
		role: String = "chip") -> void:
	for i in count:
		if out.size() >= cap:
			return
		var ang: float = TAU * float(i) / float(maxi(count, 1)) + rng.randf_range(-0.2, 0.2)
		var reach: float = rng.randf_range(0.35, 0.62)
		var off: Vector3 = centre + Vector3(cos(ang), 0.0, sin(ang)) * reach * base.x
		off += _chip_delta(rng)
		var sz := base * rng.randf_range(0.22, 0.38)
		_push(out, off, sz, rng.randf_range(-0.35, 0.35), role, cap)


static func _build_grey_ridge(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	var base_y: float = -shaped.y * 0.42
	_push(out, Vector3(0.0, base_y, 0.0), shaped * Vector3(0.92, 0.55, 0.92), 0.0, "body", cap)
	_push(out, Vector3(-HALF_VOXEL, shaped.y * 0.02, HALF_VOXEL),
		shaped * Vector3(0.72, 0.78, 0.72), rng.randf_range(-0.12, 0.12), "body", cap)
	_push(out, Vector3(0.0, shaped.y * 0.38, 0.0),
		shaped * Vector3(0.58, 0.72, 0.58), rng.randf_range(-0.08, 0.08), "body", cap)
	_push(out, Vector3(HALF_VOXEL, shaped.y * 0.72, -QUARTER_VOXEL),
		shaped * Vector3(0.42, 0.55, 0.42), rng.randf_range(-0.15, 0.15), "ridge", cap)
	_scatter_chips(out, rng, Vector3(0.0, shaped.y * 0.12, 0.0),
		shaped * Vector3(0.35, 0.35, 0.35), 6 if cap > 18 else 4, cap)
	_grey_ridge_vein_runs(out, rng, shaped, cap)
	_grey_ridge_calcite_inlays(out, rng, shaped, cap)


static func _build_dragon(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	# VISUAL_TRUTH_500 #177 — chunky mass with seed-scattered hollow pits + bright rims.
	_push(out, Vector3(0.0, -shaped.y * 0.2, 0.0),
		shaped * Vector3(0.94, 0.66, 0.94), rng.randf_range(-0.18, 0.18), "body", cap)
	_push(out, Vector3(0.0, shaped.y * 0.18, 0.0),
		shaped * Vector3(0.76, 0.58, 0.76), rng.randf_range(-0.12, 0.12), "body", cap)
	var pit_n: int = 6 if cap > 18 else 4
	for _j in pit_n:
		if out.size() + 2 > cap:
			break
		var pang: float = rng.randf_range(0.0, TAU)
		var elev: float = rng.randf_range(-shaped.y * 0.12, shaped.y * 0.38)
		var reach: float = shaped.x * rng.randf_range(0.3, 0.5)
		var surf := Vector3(cos(pang) * reach, elev, sin(pang) * reach)
		surf += _chip_delta(rng) * 0.35
		var inset_dir: Vector3 = surf
		if inset_dir.length_squared() > 0.0001:
			inset_dir = inset_dir.normalized()
		else:
			inset_dir = Vector3.UP
		var pit_off: Vector3 = surf - inset_dir * rng.randf_range(HALF_VOXEL, HALF_VOXEL * 1.5)
		if not _push(out, pit_off, shaped * Vector3(0.13, 0.15, 0.13),
				rng.randf_range(-0.2, 0.2), "pit", cap):
			break
		var rim_off: Vector3 = surf + inset_dir * rng.randf_range(HALF_VOXEL, HALF_VOXEL * 1.25)
		_push(out, rim_off, shaped * Vector3(0.22, 0.1, 0.22),
			rng.randf_range(-0.35, 0.35), "rim", cap)
	_scatter_chips(out, rng, Vector3(0.0, shaped.y * 0.05, 0.0),
		shaped * Vector3(0.26, 0.26, 0.26), 3, cap)


static func _build_river(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	_push(out, _chip_delta(rng) * 0.5,
		shaped * Vector3(0.72, 0.68, 0.72), rng.randf_range(-0.3, 0.3), "body", cap)
	var lumps: int = 7 if cap > 18 else 5
	for i in lumps:
		var ang: float = TAU * float(i) / float(lumps) + rng.randf_range(-0.35, 0.35)
		var lift: float = rng.randf_range(-shaped.y * 0.12, shaped.y * 0.08)
		var off: Vector3 = Vector3(cos(ang), lift, sin(ang)) * shaped.x * rng.randf_range(0.28, 0.48)
		off += _chip_delta(rng)
		var u: float = rng.randf_range(0.85, 1.05)
		_push(out, off, shaped * Vector3(0.42, 0.4, 0.42) * u,
			rng.randf_range(-0.5, 0.5), "body", cap)
	_scatter_chips(out, rng, Vector3.ZERO, shaped * Vector3(0.25, 0.25, 0.25), 3, cap)


static func _build_slate(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	# VISUAL_TRUTH_500 #178 — 3–5 cleaved plates with alternating horizontal overhangs.
	var plates: int = clampi(3 + rng.randi() % 3, 3, 5) if cap > 18 else 3
	var plate_h: float = shaped.y / float(maxi(plates, 1))
	var hang_x: float = 0.0
	var hang_z: float = 0.0
	for p in plates:
		var y: float = -shaped.y * 0.44 + float(p) * plate_h * 0.94
		var side: float = 1.0 if p % 2 == 0 else -1.0
		hang_x += side * HALF_VOXEL
		hang_z += (-side) * QUARTER_VOXEL
		var over_w: float = shaped.x * (1.02 + float(p) * 0.035)
		var over_d: float = shaped.z * (1.0 + float(p) * 0.02)
		var off := Vector3(
			hang_x + rng.randf_range(-QUARTER_VOXEL, QUARTER_VOXEL),
			y,
			hang_z + rng.randf_range(-QUARTER_VOXEL, QUARTER_VOXEL))
		var thin := Vector3(over_w, maxf(0.05, plate_h * 0.42), over_d)
		var role: String = "body" if p == 0 else "plate"
		_push_flat(out, off, thin, rng.randf_range(-0.14, 0.14), role, cap, p > 0)
	_scatter_chips(out, rng, Vector3(0.0, shaped.y * 0.02, 0.0),
		shaped * Vector3(0.2, 0.12, 0.2), 2, cap, "chip")


static func _build_lava(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	# VISUAL_TRUTH_500 #180 — porous composite with dense small dark pit cells on the shell.
	_push(out, Vector3(0.0, -shaped.y * 0.14, 0.0),
		shaped * Vector3(0.84, 0.7, 0.88), rng.randf_range(-0.1, 0.1), "body", cap)
	_push(out, Vector3(0.0, shaped.y * 0.24, 0.0),
		shaped * Vector3(0.64, 0.52, 0.66), rng.randf_range(-0.08, 0.08), "body", cap)
	_push(out, Vector3(HALF_VOXEL, shaped.y * 0.02, -HALF_VOXEL),
		shaped * Vector3(0.48, 0.44, 0.5), rng.randf_range(-0.15, 0.15), "body", cap)
	var budget: int = mini(cap - out.size(), 28 if cap > 18 else 14)
	for _i in budget:
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(0.22, 0.58)
		var off: Vector3 = Vector3(cos(ang) * shaped.x * rad,
			rng.randf_range(-shaped.y * 0.32, shaped.y * 0.45),
			sin(ang) * shaped.z * rad)
		off += _chip_delta(rng) * 0.4
		var pit_sz: float = rng.randf_range(0.09, 0.14)
		if not _push(out, off, shaped * Vector3(pit_sz, pit_sz * 1.1, pit_sz),
				rng.randf_range(-0.55, 0.55), "pit", cap):
			break


static func _build_sandstone(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	# VISUAL_TRUTH_500 #181 — stepped horizontal strata ledges (geometry, not colour alone).
	var strata: int = 6 if cap > 18 else 4
	var band_h: float = shaped.y / float(maxi(strata, 1))
	var base_y: float = -shaped.y * 0.44
	var step_x: float = 0.0
	for t in strata:
		var y: float = base_y + float(t) * band_h * 0.96
		step_x += HALF_VOXEL * rng.randf_range(0.85, 1.15)
		var back_shrink: float = float(t) * QUARTER_VOXEL * 0.6
		var ledge_sz := Vector3(
			maxf(0.14, shaped.x * rng.randf_range(0.96, 1.06) - back_shrink),
			maxf(0.06, band_h * rng.randf_range(0.7, 0.88)),
			maxf(0.14, shaped.z * rng.randf_range(0.94, 1.04) - back_shrink * 0.5))
		var off := Vector3(
			step_x + rng.randf_range(-QUARTER_VOXEL, QUARTER_VOXEL),
			y,
			rng.randf_range(-HALF_VOXEL, HALF_VOXEL))
		off += _chip_delta(rng) * 0.35
		var role: String = "body" if t == 0 else "ledge"
		_push_flat(out, off, ledge_sz, rng.randf_range(-0.08, 0.08), role, cap, t > 0)
	_scatter_chips(out, rng, Vector3(step_x * 0.5, shaped.y * 0.12, 0.0),
		shaped * Vector3(0.24, 0.14, 0.24), 2, cap, "chip")


# VISUAL_TRUTH_500 #206 — two-stone lean-to overhang with a shadowed shelter void.
static func generate_cave_overhang(
		rng: RandomNumberGenerator,
		span: float,
		height: float,
		kind: String,
		form_detail: int,
	) -> Dictionary:
	var resolved: String = _resolve_kind(kind)
	var detail: int = clampi(form_detail, 0, 2)
	var cap: int = max_cells_for_detail(maxi(detail, 1))
	var cells: Array[Dictionary] = []
	span = maxf(span, 0.5)
	height = maxf(height, 0.3)
	var base_y: float = -height * 0.36
	var stone_h: float = height * rng.randf_range(0.84, 0.96)
	var stone_w: float = span * rng.randf_range(0.20, 0.26)
	var half_span: float = span * 0.5
	var lean: float = rng.randf_range(0.30, 0.44)
	var steps: int = 4 if detail < 2 else 6
	for side_i in 2:
		var side: float = -1.0 if side_i == 0 else 1.0
		var foot_x: float = side * (half_span - stone_w * 0.45)
		for i in steps:
			if cells.size() >= cap:
				break
			var frac: float = float(i) / float(maxi(steps - 1, 1))
			var lift: float = base_y + stone_h * frac
			var inset: float = frac * span * lean * (-side)
			var layer_h: float = stone_h / float(steps) * rng.randf_range(0.88, 1.08)
			var sz := Vector3(
				stone_w * rng.randf_range(0.9, 1.06),
				maxf(QUARTER_VOXEL * 2.0, layer_h),
				stone_w * rng.randf_range(0.86, 1.02))
			var off := Vector3(
				foot_x + inset,
				lift + layer_h * 0.5,
				rng.randf_range(-stone_w * 0.18, stone_w * 0.18))
			var role: String = "body" if i < steps - 1 else "ridge"
			_push(cells, off, sz, rng.randf_range(-0.14, 0.14) * side, role, cap)
	var meeting_y: float = base_y + stone_h * 0.94
	var lintel_w: float = span * rng.randf_range(0.48, 0.58)
	var lintel_h: float = maxf(height * 0.11, QUARTER_VOXEL * 3.0)
	_push_flat(cells, Vector3(0.0, meeting_y + lintel_h * 0.5, 0.0),
		Vector3(lintel_w, lintel_h * 0.82, stone_w * 1.08),
		rng.randf_range(-0.06, 0.06), "keystone", cap, true)
	var shelter_center := Vector3(0.0, base_y + stone_h * 0.38, 0.0)
	if detail >= 2 and cells.size() + 2 <= cap:
		_scatter_chips(cells, rng, shelter_center,
			Vector3(stone_w * 0.55, stone_h * 0.16, stone_w * 0.55), 2, cap, "chip")
	_clamp_cells_to_budget(cells, cap)
	return {
		"kind": resolved,
		"cells": cells,
		"flat_tops": extract_flat_tops(cells),
		"interior_ao": 0.45,
		"shelter_center": shelter_center,
	}