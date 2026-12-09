extends RefCounted
class_name DriftwoodForm

const _WoodKinds = preload("res://scripts/wood_kinds.gd")

# Shapes of driftwood.
#
# THE PROBLEM. There was exactly one piece of wood: a single bezier trunk
# arcing low across the floor, plus four hard-coded side twigs. Every tank
# got the same silhouette, the hardscape "styles" only scaled how many
# voxels it was made of, and because the trunk stays near the substrate the
# whole middle and upper water column was left empty. Real driftwood in a
# planted tank is usually the opposite: a branch that climbs, forks, and
# occupies the space the fish swim in.
#
# This returns LIMBS - cubic bezier segments with a thickness taper - and
# leaves the voxelising to the caller, so the shapes are pure and testable
# and world.gd keeps its existing rendering.
#
# Coordinates are tank-relative fractions resolved against half_w / half_d
# and the substrate-to-water span, so a form reads the same in a nano cube
# and a six-footer.

enum { LOG, BRANCH, SPIDER, STUMP, MANZANITA }

const FORM_NAMES := {
	"log": LOG,        # the original: a low arc across the floor
	"branch": BRANCH,  # climbs and forks up into the water column
	"spider": SPIDER,  # low centre, many thin limbs radiating outward
	"stump": STUMP,    # squat root mass with short upward prongs
	"manzanita": MANZANITA,  # wide fan, smooth slender limbs, fine tips
}

# How much of the water column the tallest forms are allowed to occupy.
# Not 1.0: wood that touches the surface reads as a fallen tree, and it
# would also fight the floating plants for the waterline.
const BRANCH_REACH: float = 0.74
const SPIDER_REACH: float = 0.34
const STUMP_REACH: float = 0.30
const MANZANITA_REACH: float = 0.80


static func form_id(name: String) -> int:
	return int(FORM_NAMES.get(name, LOG))


static func form_name(id: int) -> String:
	for k in FORM_NAMES.keys():
		if int(FORM_NAMES[k]) == id:
			return k
	return "log"


# One limb: a cubic bezier plus the thickness at each end.
static func _limb(a: Vector3, c1: Vector3, c2: Vector3, b: Vector3,
		t0: float, t1: float, depth: int) -> Dictionary:
	return {"p0": a, "p1": c1, "p2": c2, "p3": b,
		"thick0": t0, "thick1": t1, "depth": depth}


# All limbs for a form. `rng` is seeded by the caller so a tank's wood is
# stable across reloads.
static func limbs(form: int, rng: RandomNumberGenerator,
		half_w: float, half_d: float, substrate_y: float,
		water_y: float) -> Array[Dictionary]:
	var span: float = maxf(0.5, water_y - substrate_y)
	match form:
		BRANCH:
			return _branch(rng, half_w, half_d, substrate_y, span)
		SPIDER:
			return _spider(rng, half_w, half_d, substrate_y, span)
		STUMP:
			return _stump(rng, half_w, half_d, substrate_y, span)
		MANZANITA:
			return _manzanita(rng, half_w, half_d, substrate_y, span)
		_:
			return _log(rng, half_w, half_d, substrate_y, span)


# The original silhouette, kept so existing tanks are not restyled.
static func _log(_rng: RandomNumberGenerator, hw: float, hd: float,
		sub: float, _span: float) -> Array[Dictionary]:
	# Reproduces the original trunk EXACTLY - no mirroring, no jitter. Its
	# position is baked into where every other piece of hardscape and
	# planting ends up, and a gratuitous flip here moved the polyp jar's
	# carpet out past where the layout smoke expects it.
	var out: Array[Dictionary] = []
	# The control heights are ABSOLUTE (+1.25 / +1.55 above the substrate),
	# not fractions of the water column. That is how the original was
	# written, and on a tall or spherical vessel a fraction lands somewhere
	# quite different - which moved hardscape occupancy and pushed the polyp
	# jar's carpet planting outside where the layout smoke expects it.
	out.append(_limb(
		Vector3(-hw * 0.8, sub - 0.25, -hd * 0.4),
		Vector3(-hw * 0.4, sub + 1.25, hd * 0.2),
		Vector3(hw * 0.1, sub + 1.55, hd * 0.3),
		Vector3(hw * 0.65, sub + 0.05, -hd * 0.2),
		0.62, 0.25, 0))
	return out


# A climbing, forking branch. This is the one that fills a tank: the trunk
# rises out of the substrate and splits, and the children split again, so
# there is wood at every height a fish might swim at.
static func _branch(rng: RandomNumberGenerator, hw: float, hd: float,
		sub: float, span: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var base := Vector3(
		rng.randf_range(-0.45, 0.45) * hw, sub - 0.2,
		rng.randf_range(-0.35, 0.35) * hd)
	var lean := Vector3(rng.randf_range(-0.30, 0.30),
		0.0, rng.randf_range(-0.30, 0.30))
	var top: Vector3 = base + Vector3(lean.x * hw, span * BRANCH_REACH, lean.z * hd)
	out.append(_limb(base,
		base + Vector3(lean.x * hw * 0.2, span * 0.26, lean.z * hd * 0.2),
		base + Vector3(lean.x * hw * 0.7, span * 0.54, lean.z * hd * 0.7),
		top, 0.68, 0.30, 0))
	# Forks. Two generations is enough to read as a branch without turning
	# the tank into a thicket the fish cannot path through.
	_fork(out, rng, base, top, hw, hd, span, 1)
	return out


static func _fork(out: Array[Dictionary], rng: RandomNumberGenerator,
		base: Vector3, tip: Vector3, hw: float, hd: float, span: float,
		depth: int) -> void:
	if depth > 2:
		return
	var count: int = 3 if depth == 1 else 2
	for i in count:
		var t: float = rng.randf_range(0.35, 0.85)
		var from: Vector3 = base.lerp(tip, t)
		var ang: float = rng.randf() * TAU
		var reach: float = (0.34 if depth == 1 else 0.20) * (1.0 - t * 0.35)
		var to: Vector3 = from + Vector3(
			cos(ang) * hw * reach,
			span * (0.22 if depth == 1 else 0.13),
			sin(ang) * hd * reach)
		var t0: float = 0.34 if depth == 1 else 0.20
		out.append(_limb(from,
			from.lerp(to, 0.35) + Vector3(0.0, span * 0.04, 0.0),
			from.lerp(to, 0.7),
			to, t0, t0 * 0.32, depth))
		if depth == 1 and rng.randf() < 0.7:
			_fork(out, rng, from, to, hw, hd, span, depth + 1)


# Spiderwood: a low hub with thin limbs snaking outward across the floor.
static func _spider(rng: RandomNumberGenerator, hw: float, hd: float,
		sub: float, span: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hub := Vector3(rng.randf_range(-0.3, 0.3) * hw, sub + span * 0.06,
		rng.randf_range(-0.3, 0.3) * hd)
	var n: int = rng.randi_range(6, 8)
	for i in n:
		var ang: float = TAU * (float(i) + rng.randf_range(-0.2, 0.2)) / float(n)
		var reach: float = rng.randf_range(0.45, 0.85)
		var to: Vector3 = hub + Vector3(cos(ang) * hw * reach,
			span * SPIDER_REACH * rng.randf_range(0.3, 1.0),
			sin(ang) * hd * reach)
		to.x = clampf(to.x, -hw * 0.92, hw * 0.92)
		to.z = clampf(to.z, -hd * 0.92, hd * 0.92)
		out.append(_limb(hub,
			hub.lerp(to, 0.3) + Vector3(0.0, span * 0.05, 0.0),
			hub.lerp(to, 0.72) + Vector3(0.0, span * 0.02, 0.0),
			to, 0.34, 0.13, 0))
		# VISUAL_TRUTH_500 #190 — recursive 2-way tip forks (two generations).
		_spider_fork(out, rng, hub, to, hw, hd, span, 1)
	return out


static func _spider_fork(out: Array[Dictionary], rng: RandomNumberGenerator,
		base: Vector3, tip: Vector3, hw: float, hd: float, span: float,
		depth: int) -> void:
	if depth > 2:
		return
	var fork_from: Vector3 = base.lerp(tip, rng.randf_range(0.58, 0.82))
	var limb_dir: Vector3 = (tip - fork_from)
	if limb_dir.length_squared() < 0.0001:
		limb_dir = Vector3.FORWARD
	else:
		limb_dir = limb_dir.normalized()
	var horiz := Vector3(-limb_dir.z, 0.0, limb_dir.x).normalized()
	var reach: float = (0.26 if depth == 1 else 0.16) * (1.15 - float(depth) * 0.22)
	for side in [-1.0, 1.0]:
		var ang_jitter: float = rng.randf_range(-0.22, 0.22)
		var perp: Vector3 = horiz.rotated(Vector3.UP, ang_jitter * side)
		var to: Vector3 = fork_from + limb_dir * hw * reach * 0.42 \
			+ perp * side * hw * reach * 0.58
		to.y += span * (0.05 if depth == 1 else 0.025)
		to.x = clampf(to.x, -hw * 0.92, hw * 0.92)
		to.z = clampf(to.z, -hd * 0.92, hd * 0.92)
		var t0: float = 0.22 if depth == 1 else 0.12
		out.append(_limb(fork_from,
			fork_from.lerp(to, 0.35) + Vector3(0.0, span * 0.02, 0.0),
			fork_from.lerp(to, 0.72),
			to, t0, t0 * 0.30, depth))
		_spider_fork(out, rng, fork_from, to, hw, hd, span, depth + 1)


# A squat root mass - wide and low, with short prongs.
static func _stump(rng: RandomNumberGenerator, hw: float, hd: float,
		sub: float, span: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := Vector3(rng.randf_range(-0.4, 0.4) * hw, sub - 0.15,
		rng.randf_range(-0.4, 0.4) * hd)
	var top := c + Vector3(
		rng.randf_range(-0.05, 0.05) * hw,
		span * STUMP_REACH * 0.6,
		rng.randf_range(-0.05, 0.05) * hd)
	out.append(_limb(c,
		c + Vector3(0.0, span * 0.08, 0.0),
		c + Vector3(0.0, span * 0.14, 0.0),
		top, 1.15, 0.42, 0))
	# A short jagged cap so the cut face is not a flat disc.
	var jag: Vector3 = top + Vector3(
		rng.randf_range(-0.08, 0.08) * hw, span * 0.05,
		rng.randf_range(-0.08, 0.08) * hd)
	out.append(_limb(top, top.lerp(jag, 0.4), top.lerp(jag, 0.7), jag, 0.36, 0.14, 1))
	var n: int = rng.randi_range(3, 5)
	for i in n:
		var ang: float = TAU * float(i) / float(n) + rng.randf_range(-0.3, 0.3)
		var to: Vector3 = c + Vector3(cos(ang) * hw * 0.30,
			span * STUMP_REACH * rng.randf_range(0.5, 1.0),
			sin(ang) * hd * 0.30)
		out.append(_limb(c + Vector3(0.0, span * 0.05, 0.0),
			c.lerp(to, 0.4), c.lerp(to, 0.75), to, 0.40, 0.18, 1))
	for i in 4:
		var ang: float = TAU * (float(i) + 0.5) / 4.0
		var flare: Vector3 = c + Vector3(cos(ang) * hw * 0.24, span * 0.03, sin(ang) * hd * 0.24)
		out.append(_limb(c,
			c.lerp(flare, 0.35), c.lerp(flare, 0.7), flare, 0.62, 0.16, 1))
	# VISUAL_TRUTH_500 #189 — root wads: short ground-hugging roots into substrate.
	var root_n: int = rng.randi_range(10, 14)
	for i in root_n:
		var rang: float = TAU * float(i) / float(root_n) + rng.randf_range(-0.28, 0.28)
		var rad: float = rng.randf_range(0.16, 0.40)
		var root_base := c + Vector3(0.0, sub - 0.04, 0.0)
		var root_tip := c + Vector3(
			cos(rang) * hw * rad,
			sub - rng.randf_range(0.10, 0.26),
			sin(rang) * hd * rad)
		out.append(_limb(root_base,
			root_base.lerp(root_tip, 0.32) + Vector3(0.0, -0.05, 0.0),
			root_base.lerp(root_tip, 0.68) + Vector3(0.0, -0.02, 0.0),
			root_tip, 0.48, 0.12, 2))
	return out


# Manzanita: open fan of smooth, slender branches with fine multi-tip ends.
static func _manzanita(rng: RandomNumberGenerator, hw: float, hd: float,
		sub: float, span: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var base := Vector3(
		rng.randf_range(-0.35, 0.35) * hw, sub - 0.12,
		rng.randf_range(-0.35, 0.35) * hd)
	var trunk_top := base + Vector3(0.0, span * MANZANITA_REACH * 0.18, 0.0)
	out.append(_limb(base,
		base + Vector3(0.0, span * 0.06, 0.0),
		base + Vector3(0.0, span * 0.12, 0.0),
		trunk_top, 0.52, 0.28, 0))
	var main_n: int = rng.randi_range(4, 6)
	var fan_offset: float = rng.randf_range(0.0, TAU)
	for i in main_n:
		# Wide fan — limbs spread with generous yaw between neighbours.
		var ang: float = fan_offset + TAU * (float(i) + rng.randf_range(-0.12, 0.12)) \
			/ float(main_n) * 1.35
		var reach: float = rng.randf_range(0.62, 0.92)
		var lift: float = span * MANZANITA_REACH * rng.randf_range(0.72, 1.0)
		var tip: Vector3 = trunk_top + Vector3(
			cos(ang) * hw * reach * 0.78,
			lift,
			sin(ang) * hd * reach * 0.78)
		tip.x = clampf(tip.x, -hw * 0.90, hw * 0.90)
		tip.z = clampf(tip.z, -hd * 0.90, hd * 0.90)
		out.append(_limb(trunk_top,
			trunk_top.lerp(tip, 0.28) + Vector3(0.0, span * 0.10, 0.0),
			trunk_top.lerp(tip, 0.68),
			tip, 0.36, 0.10, 0))
		_manzanita_tips(out, rng, trunk_top, tip, hw, hd, span, 1)
	return out


static func _manzanita_tips(out: Array[Dictionary], rng: RandomNumberGenerator,
		base: Vector3, tip: Vector3, hw: float, hd: float, span: float,
		depth: int) -> void:
	if depth > 2:
		return
	var fork_from: Vector3 = base.lerp(tip, rng.randf_range(0.62, 0.88))
	var along: Vector3 = (tip - fork_from)
	if along.length_squared() < 0.0001:
		along = Vector3.UP
	else:
		along = along.normalized()
	var horiz := Vector3(-along.z, 0.0, along.x).normalized()
	var branch_n: int = 3 if depth == 1 else 2
	for j in branch_n:
		var spread: float = TAU * float(j) / float(branch_n) + rng.randf_range(-0.2, 0.2)
		var dir: Vector3 = (horiz.rotated(Vector3.UP, spread) * 0.65 + along * 0.35).normalized()
		var reach: float = (0.24 if depth == 1 else 0.14) * rng.randf_range(0.85, 1.0)
		var to: Vector3 = fork_from + dir * hw * reach
		to.y += span * (0.04 if depth == 1 else 0.02)
		var t0: float = 0.18 if depth == 1 else 0.09
		out.append(_limb(fork_from,
			fork_from.lerp(to, 0.34),
			fork_from.lerp(to, 0.72) + Vector3(0.0, span * 0.01, 0.0),
			to, t0, t0 * 0.28, depth))
		if depth < 2:
			_manzanita_tips(out, rng, fork_from, to, hw, hd, span, depth + 1)


# VISUAL_TRUTH_500 #188 — cubic ease along the bezier: thick at the base,
# pinching smoothly to a fine tip (replaces flat linear lerp at voxel time).
static func limb_radius_at(thick0: float, thick1: float, t: float) -> float:
	var along: float = clampf(t, 0.0, 1.0)
	var taper_t: float = along * along * along
	return lerpf(thick0, thick1, taper_t)


# Total limb count, for a caller budgeting voxels.
static func limb_steps(limb: Dictionary, base_steps: int) -> int:
	var d: int = int(limb.get("depth", 0))
	return maxi(4, int(round(float(base_steps) * pow(0.62, float(d)))))


# VISUAL_TRUTH_500 #019 / #187 — octagonal cross-section shell boxes around
# the core cube for LOG, BRANCH, SPIDER, and STUMP (and MANZANITA). 1+ adds
# face shells on ±normal plus chamfer shells on the two diagonals so thick
# limbs read as octagonal prisms; `radius` is the limb thickness at this
# station and should follow the bezier taper.
# VISUAL_TRUTH_500 #209 — tier 0 (Potato) skips all shells; callers keep
# legacy core-only boxes unchanged.

const SHELL_MIN_RADIUS: float = 0.14
const SHELL_FACE_ALONG_NORMAL: float = 0.38
const SHELL_FACE_ALONG_TANGENT: float = 0.20
const SHELL_FACE_SCALE: Vector3 = Vector3(0.42, 0.28, 0.58)
const SHELL_CHAMFER_ALONG_DIAG: float = 0.27
const SHELL_CHAMFER_SCALE: Vector3 = Vector3(0.34, 0.24, 0.44)
const BARK_RIDGE_MIN_RADIUS: float = 0.24
const BARK_RIDGE_FACE_PULL: float = 0.44
const BARK_RIDGE_ALONG_TANGENT: float = 0.34
const BARK_RIDGE_SCALE: Vector3 = Vector3(0.2, 0.12, 0.24)

# VISUAL_TRUTH_500 #207 — per wood-piece instance budgets by form_detail tier.
const FORM_BUDGETS: Dictionary = {
	"wood_piece": {0: 6, 1: 140, 2: 360},
}
const MAX_CELLS_BY_DETAIL: Dictionary = FORM_BUDGETS["wood_piece"]

# VISUAL_TRUTH_500 #192 — dark knot discs on shed-branch scars along thick limbs.
const KNOT_MIN_RADIUS: float = 0.38
const KNOT_FACE_PULL: float = 0.36
const KNOT_DISC_SCALE: Vector3 = Vector3(0.30, 0.09, 0.30)

const ANCHOR_SOCKET_MIN_REACH: float = 0.18
const HOLLOW_LOG_BORE_FRAC: float = 0.46
const HOLLOW_LOG_RIM_FRAC: float = 0.09
const QUARTER_VOXEL: float = 0.25

# VISUAL_TRUTH_500 #196 — same bed burial as stones (#186): sink ~12 % of height.
const BASE_BURY_FRAC: float = 0.12
# VISUAL_TRUTH_500 #195 — #162 wet-dry band at the meniscus (shader + CPU fallback).
const WATERLINE_BAND_HALF: float = 0.35
const WATERLINE_WET_MIX: float = 0.65
const EMERGENT_TOP_REACH_FRAC: float = 0.62


static func base_bury_offset(scale_y: float) -> float:
	return -BASE_BURY_FRAC * maxf(scale_y, 0.0)


static func buried_y(position: Vector3, scale_y: float) -> float:
	return position.y + base_bury_offset(scale_y)


static func _should_bury_wood_base(position: Vector3, scale_y: float,
		substrate_y: float) -> bool:
	var half: float = maxf(scale_y, QUARTER_VOXEL) * 0.5
	return position.y - half <= substrate_y + 0.08


static func apply_wood_placement_rules(cells: Array, substrate_y: float,
		water_y: float, limb_specs: Array) -> void:
	var tall: bool = form_near_surface(limb_specs, substrate_y, water_y)
	for i in cells.size():
		if not (cells[i] is Dictionary):
			continue
		var cell: Dictionary = cells[i]
		var pos: Vector3 = cell.get("position", Vector3.ZERO)
		var scale: Vector3 = cell.get("scale", Vector3.ONE)
		if _should_bury_wood_base(pos, scale.y, substrate_y):
			pos.y += base_bury_offset(scale.y)
			cell["position"] = pos
		if tall:
			var wet: float = waterline_wet_strength(pos.y, water_y)
			if wet > 0.02:
				cell["wet_line"] = wet


static func waterline_wet_strength(y: float, water_y: float) -> float:
	var d: float = absf(y - water_y)
	if d >= WATERLINE_BAND_HALF:
		return 0.0
	var band: float = 1.0 - smoothstep(0.0, WATERLINE_BAND_HALF, d)
	return band * WATERLINE_WET_MIX


static func form_near_surface(limb_specs: Array, substrate_y: float,
		water_y: float) -> bool:
	var span: float = maxf(0.5, water_y - substrate_y)
	var reach: float = 0.0
	for limb in limb_specs:
		if not (limb is Dictionary):
			continue
		for key in ["p0", "p1", "p2", "p3"]:
			var p: Vector3 = limb[key]
			reach = maxf(reach, p.y - substrate_y)
	return reach >= span * EMERGENT_TOP_REACH_FRAC


static func push_hardscape_surface_uniforms(mat: ShaderMaterial, water_y: float,
		wet_line_y: float = 99.0) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("water_surface_y", water_y)
	mat.set_shader_parameter("wet_line_y", wet_line_y)


# Placement helpers for world.gd's inline voxel loop (#196 / #195).
static func placement_tuned_position(position: Vector3, voxel_size: float,
		substrate_y: float) -> Vector3:
	var pos: Vector3 = position
	if _should_bury_wood_base(pos, voxel_size, substrate_y):
		pos.y += base_bury_offset(voxel_size)
	return pos


static func voxel_waterline_wet(position: Vector3, water_y: float,
		limb_specs: Array, substrate_y: float) -> float:
	if not form_near_surface(limb_specs, substrate_y, water_y):
		return 0.0
	return waterline_wet_strength(position.y, water_y)


static func section_binormal(tangent: Vector3, normal: Vector3) -> Vector3:
	var b := tangent.cross(normal)
	if b.length_squared() < 0.0001:
		return Vector3.FORWARD
	return b.normalized()


# True when chamfered octagonal shells should wrap each limb station (#209).
static func octagonal_profile_enabled(form_detail: int) -> bool:
	return form_detail > 0


static func octagonal_section_offsets(radius: float, normal: Vector3,
		binormal: Vector3, tangent: Vector3, form_detail: int = 2,
		band: float = 0.5, smooth_bark: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not octagonal_profile_enabled(form_detail) or radius < SHELL_MIN_RADIUS:
		return out
	normal = normal.normalized()
	binormal = binormal.normalized()
	tangent = tangent.normalized()
	var along_t: Vector3 = tangent * (band - 0.5) * radius * SHELL_FACE_ALONG_TANGENT
	for dx in [-1, 1]:
		var off: Vector3 = normal * float(dx) * radius * SHELL_FACE_ALONG_NORMAL + along_t
		out.append(_section_shell(off, radius * SHELL_FACE_SCALE, "face"))
	var chamfer_dirs: Array[Vector3] = [
		(normal + binormal).normalized(),
		(normal - binormal).normalized(),
	]
	for d in chamfer_dirs:
		var off: Vector3 = d * radius * SHELL_CHAMFER_ALONG_DIAG + along_t
		out.append(_section_shell(off, radius * SHELL_CHAMFER_SCALE, "chamfer"))
	for spec in bark_ridge_offsets(radius, normal, binormal, tangent, form_detail,
			smooth_bark, band):
		out.append(spec)
	return out


# VISUAL_TRUTH_500 #191 — lengthwise bark ridges on thick limbs (not manzanita).
static func bark_ridge_offsets(radius: float, normal: Vector3, binormal: Vector3,
		tangent: Vector3, form_detail: int, smooth_bark: bool,
		band: float = 0.5) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if smooth_bark or form_detail < 2 or radius < BARK_RIDGE_MIN_RADIUS:
		return out
	normal = normal.normalized()
	binormal = binormal.normalized()
	tangent = tangent.normalized()
	if fmod(band * 5.0, 1.0) > 0.42:
		return out
	var along: Vector3 = tangent * radius * BARK_RIDGE_ALONG_TANGENT
	for side in [-1, 1]:
		var face: Vector3 = (normal + binormal * float(side) * 0.55).normalized()
		var off: Vector3 = face * radius * BARK_RIDGE_FACE_PULL + along
		out.append(_section_shell(off, radius * BARK_RIDGE_SCALE, "ridge"))
	return out


static func _section_shell(offset: Vector3, scale: Vector3, role: String) -> Dictionary:
	return {"offset": offset, "scale": scale, "role": role}


static func max_cells_for_detail(form_detail: int) -> int:
	var tier: int = clampi(form_detail, 0, 2)
	return int(MAX_CELLS_BY_DETAIL.get(tier, MAX_CELLS_BY_DETAIL[2]))


static func _bezier_cubic(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		t: float) -> Vector3:
	var along: float = clampf(t, 0.0, 1.0)
	var u: float = 1.0 - along
	var uu: float = u * u
	var tt: float = along * along
	return uu * u * p0 + 3.0 * uu * along * p1 + 3.0 * u * tt * p2 + tt * along * p3


static func _socket_bucket(pos: Vector3) -> Vector3i:
	return Vector3i(
		int(round(pos.x * 4.0)),
		int(round(pos.y * 4.0)),
		int(round(pos.z * 4.0)))


static func _append_cell(cells: Array[Dictionary], cap: int, position: Vector3,
		scale: Vector3, role: String) -> bool:
	if cells.size() >= cap:
		return false
	cells.append({"position": position, "scale": scale, "role": role})
	return true


# VISUAL_TRUTH_500 #204 — epiphyte snap points on upper limbs and fork surfaces.
static func anchor_sockets(rng: RandomNumberGenerator, form: int, limb_specs: Array,
		half_w: float, half_d: float, substrate_y: float,
		water_y: float) -> Array[Vector3]:
	var span: float = maxf(0.5, water_y - substrate_y)
	var min_y: float = substrate_y + span * ANCHOR_SOCKET_MIN_REACH
	var sockets: Array[Vector3] = []
	var seen: Dictionary = {}
	for i in limb_specs.size():
		var limb: Dictionary = limb_specs[i]
		var depth: int = int(limb.get("depth", 0))
		var thick0: float = float(limb.get("thick0", 0.0))
		if depth >= 1:
			var fork: Vector3 = limb["p0"]
			if fork.y >= min_y:
				var bucket: Vector3i = _socket_bucket(fork)
				if not seen.has(bucket):
					seen[bucket] = true
					sockets.append(fork + Vector3(0.0, thick0 * 0.08, 0.0))
		if thick0 < 0.26 and depth > 0:
			continue
		var limb_rng := RandomNumberGenerator.new()
		limb_rng.seed = rng.seed ^ (i * 0x9E37) ^ (depth * 0x517)
		var sample_n: int = 1 if depth > 0 else 2
		for _j in sample_n:
			var t: float = limb_rng.randf_range(0.44, 0.86)
			var p: Vector3 = _bezier_cubic(limb["p0"], limb["p1"], limb["p2"], limb["p3"], t)
			if p.y < min_y:
				continue
			var bucket_p: Vector3i = _socket_bucket(p)
			if seen.has(bucket_p):
				continue
			seen[bucket_p] = true
			var jitter := Vector3(
				limb_rng.randf_range(-0.06, 0.06) * half_w * 0.04,
				limb_rng.randf_range(0.05, 0.14) * thick0,
				limb_rng.randf_range(-0.06, 0.06) * half_d * 0.04)
			sockets.append(p + jitter)
	if form == MANZANITA and sockets.size() > 6:
		sockets.resize(6)
	return sockets


# VISUAL_TRUTH_500 #192
static func knot_disc_offsets(rng: RandomNumberGenerator, radius: float,
		normal: Vector3, binormal: Vector3, tangent: Vector3, form_detail: int,
		limb_index: int, station_t: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if form_detail < 1 or radius < KNOT_MIN_RADIUS:
		return out
	if station_t < 0.14 or station_t > 0.82:
		return out
	var knot_rng := RandomNumberGenerator.new()
	knot_rng.seed = rng.seed ^ (limb_index * 0x85EBCA6B) ^ int(station_t * 8192.0)
	if knot_rng.randf() > 0.68:
		return out
	normal = normal.normalized()
	binormal = binormal.normalized()
	tangent = tangent.normalized()
	var disc_n: int = knot_rng.randi_range(1, 2)
	for _k in disc_n:
		var face: Vector3 = (
			normal * knot_rng.randf_range(-1.0, 1.0)
			+ binormal * knot_rng.randf_range(-1.0, 1.0)
		).normalized()
		var along: Vector3 = tangent * radius * knot_rng.randf_range(-0.24, 0.24)
		var off: Vector3 = face * radius * KNOT_FACE_PULL + along
		var disc_scale: Vector3 = KNOT_DISC_SCALE * radius
		out.append(_section_shell(off, disc_scale, "knot"))
	return out


# VISUAL_TRUTH_500 #193 — hollow swim-through log tube (dark bore, bright worn rims).
static func hollow_log_specs(rng: RandomNumberGenerator, length: float,
		radius: float, form_detail: int) -> Dictionary:
	length = maxf(length, 0.6)
	radius = maxf(radius, SHELL_MIN_RADIUS)
	var budget: int = max_cells_for_detail(form_detail)
	var bore_r: float = radius * rng.randf_range(
		HOLLOW_LOG_BORE_FRAC * 0.94, HOLLOW_LOG_BORE_FRAC * 1.12)
	var pack := {
		"form": LOG,
		"variant": "hollow",
		"limbs": _hollow_log_limb_specs(length, radius),
		"cells": [] as Array[Dictionary],
		"bore_radius": bore_r,
	}
	if not octagonal_profile_enabled(form_detail) or budget <= 0:
		return pack
	var cells: Array[Dictionary] = []
	var axis_yaw: float = rng.randf_range(-0.35, 0.35)
	var axis := Vector3(cos(axis_yaw), rng.randf_range(-0.06, 0.06), sin(axis_yaw))
	if axis.length_squared() < 0.0001:
		axis = Vector3.RIGHT
	else:
		axis = axis.normalized()
	var normal: Vector3 = axis.cross(Vector3.UP)
	if normal.length_squared() < 0.01:
		normal = axis.cross(Vector3.FORWARD)
	normal = normal.normalized()
	var wood_binormal: Vector3 = section_binormal(axis, normal)
	var ring_n: int = 6 if form_detail < 2 else 8
	var per_station: int = maxi(ring_n * 2, 1)
	var steps: int = clampi(int(round(length / maxf(radius, 0.2) * 10.0)), 6, 36)
	steps = mini(steps, maxi(1, int(floor(float(budget) / float(per_station)))))
	for s in range(steps + 1):
		if cells.size() >= budget:
			break
		var t: float = float(s) / float(maxi(steps, 1))
		var center: Vector3 = axis * (t - 0.5) * length
		var at_rim: bool = t <= HOLLOW_LOG_RIM_FRAC or t >= 1.0 - HOLLOW_LOG_RIM_FRAC
		var thick: float = lerpf(radius, radius * 0.88, t)
		for i in ring_n:
			if cells.size() >= budget:
				break
			var ang: float = TAU * float(i) / float(ring_n)
			var radial: Vector3 = (normal * cos(ang) + wood_binormal * sin(ang)).normalized()
			var inner_pos: Vector3 = center + radial * bore_r
			var inner_scale: Vector3 = Vector3(thick * 0.14, thick * 0.12, thick * 0.14)
			_append_cell(cells, budget, inner_pos, inner_scale, "hollow_interior")
			var outer_pos: Vector3 = center + radial * thick * 0.92
			var outer_role: String = "hollow_rim" if at_rim else "core"
			var outer_scale: Vector3 = Vector3(thick * 0.22, thick * 0.20, thick * 0.22)
			_append_cell(cells, budget, outer_pos, outer_scale, outer_role)
		if octagonal_profile_enabled(form_detail):
			for shell_spec in octagonal_section_offsets(
					thick, normal, wood_binormal, axis, form_detail, t, false):
				if cells.size() >= budget:
					break
				var sh_off: Vector3 = shell_spec["offset"]
				var sh_scale: Vector3 = shell_spec["scale"]
				var shell_role: String = String(shell_spec.get("role", "face"))
				if at_rim:
					shell_role = "hollow_rim"
				_append_cell(cells, budget, center + sh_off, sh_scale, shell_role)
	if cells.size() > budget:
		cells.resize(budget)
	pack["cells"] = cells
	pack["axis"] = axis
	return pack


static func _hollow_log_limb_specs(length: float, radius: float) -> Array:
	var half: float = length * 0.5
	var a := Vector3(-half, 0.0, 0.0)
	var b := Vector3(half, 0.0, 0.0)
	return [_limb(a, a.lerp(b, 0.33), a.lerp(b, 0.66), b, radius, radius * 0.88, 0)]


# Budget-aware voxel spec builder (cells + anchor sockets) for world/smoke consumers.
static func build_voxel_specs(form: int, rng: RandomNumberGenerator,
		half_w: float, half_d: float, substrate_y: float, water_y: float,
		form_detail: int, step_scale: float = 1.0) -> Dictionary:
	var limb_specs: Array = limbs(form, rng, half_w, half_d, substrate_y, water_y)
	var sockets: Array[Vector3] = anchor_sockets(rng, form, limb_specs,
		half_w, half_d, substrate_y, water_y)
	var budget: int = max_cells_for_detail(form_detail)
	var cells: Array[Dictionary] = []
	if not octagonal_profile_enabled(form_detail) or budget <= 0:
		return {"cells": cells, "anchor_sockets": sockets}
	var base_steps: int = maxi(4, int(round(80.0 * maxf(step_scale, 0.001))))
	var smooth_bark: bool = form == MANZANITA
	for limb_i in limb_specs.size():
		if cells.size() >= budget:
			break
		var limb: Dictionary = limb_specs[limb_i]
		var l0: Vector3 = limb["p0"]
		var l1: Vector3 = limb["p1"]
		var l2: Vector3 = limb["p2"]
		var l3: Vector3 = limb["p3"]
		var thick0: float = float(limb["thick0"])
		var thick1: float = float(limb["thick1"])
		var steps: int = mini(limb_steps(limb, base_steps), budget - cells.size())
		for s in range(steps + 1):
			if cells.size() >= budget:
				break
			var t: float = float(s) / float(maxi(steps, 1))
			var p: Vector3 = _bezier_cubic(l0, l1, l2, l3, t)
			var size: float = limb_radius_at(thick0, thick1, t)
			var next_t: float = minf(t + 0.01, 1.0)
			var prev_t: float = maxf(t - 0.01, 0.0)
			var tangent: Vector3 = _bezier_cubic(l0, l1, l2, l3, next_t) \
				- _bezier_cubic(l0, l1, l2, l3, prev_t)
			if tangent.length_squared() < 0.0001:
				tangent = Vector3.RIGHT
			tangent = tangent.normalized()
			var normal: Vector3 = tangent.cross(Vector3.UP)
			if normal.length_squared() < 0.01:
				normal = Vector3.BACK
			else:
				normal = normal.normalized()
			var band: float = 0.5 + 0.5 * sin(t * TAU * 3.0)
			_append_cell(cells, budget, p, Vector3(size, size, size), "core")
			var wood_binormal: Vector3 = section_binormal(tangent, normal)
			for knot_spec in knot_disc_offsets(rng, size, normal, wood_binormal,
					tangent, form_detail, limb_i, t):
				if cells.size() >= budget:
					break
				var knot_off: Vector3 = knot_spec["offset"]
				var knot_scale: Vector3 = knot_spec["scale"]
				_append_cell(cells, budget, p + knot_off, knot_scale, "knot")
			for shell_spec in octagonal_section_offsets(
					size, normal, wood_binormal, tangent, form_detail, band,
					smooth_bark):
				if cells.size() >= budget:
					break
				var sh_off: Vector3 = shell_spec["offset"]
				var sh_scale: Vector3 = shell_spec["scale"]
				var shell_role: String = String(shell_spec.get("role", "shell"))
				_append_cell(cells, budget, p + sh_off, sh_scale, shell_role)
	if cells.size() > budget:
		cells.resize(budget)
	apply_wood_placement_rules(cells, substrate_y, water_y, limb_specs)
	return {
		"cells": cells,
		"anchor_sockets": sockets,
		"surface_uniforms": _WoodKinds.hardscape_surface_uniforms(water_y),
		"near_surface": form_near_surface(limb_specs, substrate_y, water_y),
	}
