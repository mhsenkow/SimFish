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

const MAX_CELLS_PER_STONE: int = 48
const HALF_VOXEL: float = 0.5
const QUARTER_VOXEL: float = 0.25


static func generate_cluster(kind: String, size: Vector3, seed_val: int,
		form_detail: int = 2) -> Array[Dictionary]:
	if form_detail <= 0:
		return _legacy_potato(size)
	var resolved: String = _resolve_kind(kind)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var shaped: Vector3 = StoneKinds.apply_shape(resolved, size)
	var detail: int = clampi(form_detail, 1, 2)
	var cap: int = _detail_cap(detail)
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
	return out


# Shared geology for one tank (#208): every stone leans and veins the same way
# unless a layout deliberately mixes kinds.
static func family_params(tank_seed: int, kind: String) -> Dictionary:
	var ts: float = float(tank_seed)
	var strata := Vector3(sin(ts * 0.13) * 0.28, 0.0, cos(ts * 0.17) * 0.22)
	var yaw: float = ts * 0.093 + 0.31
	return {
		"kind": _resolve_kind(kind),
		"strata_angle": strata,
		"vein_dir": Vector3(cos(yaw), 0.12, sin(yaw)).normalized(),
	}


static func _legacy_potato(size: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.append(_spec(Vector3.ZERO, size, 0.0, "body"))
	return out


static func _resolve_kind(kind: String) -> String:
	if StoneKinds.KINDS.has(kind):
		return kind
	return "grey_ridge"


static func _detail_cap(form_detail: int) -> int:
	if form_detail <= 1:
		return mini(18, MAX_CELLS_PER_STONE)
	return MAX_CELLS_PER_STONE


static func _spec(offset: Vector3, scale: Vector3, rot_y: float, role: String) -> Dictionary:
	return {"offset": offset, "scale": scale, "rot_y": rot_y, "role": role}


static func _push(out: Array[Dictionary], offset: Vector3, scale: Vector3,
		rot_y: float, role: String, cap: int) -> bool:
	if out.size() >= cap:
		return false
	out.append(_spec(offset, scale, rot_y, role))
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


static func _build_dragon(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	_push(out, Vector3(0.0, -shaped.y * 0.18, 0.0),
		shaped * Vector3(0.95, 0.68, 0.95), rng.randf_range(-0.2, 0.2), "body", cap)
	_push(out, Vector3(0.0, shaped.y * 0.22, 0.0),
		shaped * Vector3(0.78, 0.62, 0.78), rng.randf_range(-0.15, 0.15), "body", cap)
	for i in 3:
		var ang: float = rng.randf_range(0.0, TAU)
		var off: Vector3 = Vector3(cos(ang), rng.randf_range(-0.1, 0.28), sin(ang)) \
			* shaped.x * rng.randf_range(0.38, 0.55)
		off += _chip_delta(rng)
		_push(out, off, shaped * Vector3(0.42, 0.38, 0.42),
			rng.randf_range(-0.4, 0.4), "body", cap)
	var pit_n: int = 5 if cap > 18 else 3
	for _j in pit_n:
		var pang: float = rng.randf_range(0.0, TAU)
		var pit_off: Vector3 = Vector3(cos(pang), rng.randf_range(0.0, shaped.y * 0.35), sin(pang)) \
			* shaped.x * 0.32
		pit_off += _chip_delta(rng)
		_push(out, pit_off, shaped * Vector3(0.26, 0.28, 0.26),
			rng.randf_range(-0.25, 0.25), "pit", cap)
	_scatter_chips(out, rng, Vector3(0.0, 0.0, 0.0), shaped * Vector3(0.3, 0.3, 0.3), 4, cap)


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
	var plates: int = 5 if cap > 18 else 3
	var plate_h: float = shaped.y / float(maxi(plates, 1))
	var stagger_x: float = 0.0
	for p in plates:
		var y: float = -shaped.y * 0.42 + float(p) * plate_h * 0.92
		stagger_x = HALF_VOXEL if p % 2 == 0 else -HALF_VOXEL
		var off := Vector3(stagger_x + rng.randf_range(-QUARTER_VOXEL, QUARTER_VOXEL),
			y, rng.randf_range(-HALF_VOXEL, HALF_VOXEL))
		var thin := Vector3(shaped.x * rng.randf_range(0.92, 1.12), plate_h * 0.85,
			shaped.z * rng.randf_range(0.92, 1.12))
		var role: String = "plate" if p > 0 else "body"
		_push(out, off, thin, rng.randf_range(-0.18, 0.18), role, cap)
	_scatter_chips(out, rng, Vector3(0.0, shaped.y * 0.05, 0.0),
		shaped * Vector3(0.22, 0.15, 0.22), 3, cap, "chip")


static func _build_lava(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	_push(out, Vector3(0.0, -shaped.y * 0.12, 0.0),
		shaped * Vector3(0.82, 0.72, 0.86), rng.randf_range(-0.12, 0.12), "body", cap)
	_push(out, Vector3(0.0, shaped.y * 0.28, 0.0),
		shaped * Vector3(0.62, 0.55, 0.64), rng.randf_range(-0.1, 0.1), "body", cap)
	var pores: int = 16 if cap > 18 else 9
	for i in pores:
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(0.25, 0.55)
		var off: Vector3 = Vector3(cos(ang) * shaped.x * rad,
			rng.randf_range(-shaped.y * 0.25, shaped.y * 0.42),
			sin(ang) * shaped.z * rad)
		off += _chip_delta(rng)
		_push(out, off, shaped * Vector3(0.18, 0.2, 0.18) * rng.randf_range(0.8, 1.2),
			rng.randf_range(-0.6, 0.6), "pore", cap)


static func _build_sandstone(out: Array[Dictionary], rng: RandomNumberGenerator,
		shaped: Vector3, cap: int) -> void:
	var tiers: int = 6 if cap > 18 else 4
	var tier_h: float = shaped.y / float(maxi(tiers, 1))
	for t in tiers:
		var y: float = -shaped.y * 0.42 + float(t) * tier_h * 0.95
		var inset: float = float(t) * QUARTER_VOXEL
		var tier_sz := Vector3(
			maxf(0.12, shaped.x * rng.randf_range(0.95, 1.08) - inset),
			maxf(0.08, tier_h * rng.randf_range(0.82, 0.95)),
			maxf(0.12, shaped.z * rng.randf_range(0.95, 1.08) - inset))
		var off := Vector3(rng.randf_range(-HALF_VOXEL, HALF_VOXEL), y,
			rng.randf_range(-HALF_VOXEL, HALF_VOXEL))
		off += _chip_delta(rng) * 0.5
		var role: String = "ledge" if t > 0 else "body"
		_push(out, off, tier_sz, rng.randf_range(-0.12, 0.12), role, cap)
	_scatter_chips(out, rng, Vector3(0.0, shaped.y * 0.1, 0.0),
		shaped * Vector3(0.28, 0.2, 0.28), 3, cap, "chip")