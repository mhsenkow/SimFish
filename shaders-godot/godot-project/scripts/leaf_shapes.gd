# Leaf shape builders for different plant forms.
#
# Each function returns an Array of MeshInstance3D nodes representing a single
# leaf, positioned in local space ready to be parented to a plant node.
# Leaf shapes are the key visual differentiator between plant species:
#
#   paddle      — wide, flat, pointed oval (Cryptocoryne, Amazon Sword)
#   ribbon      — long, narrow, tapered tip (Vallisneria, Sagittaria)
#   lance       — medium width, pointed both ends (Ludwigia, Rotala)
#   needle      — very thin, grass-like (Eleocharis, Hairgrass)
#   oval        — short, rounded (Anubias, Bucephalandra)
#   round       — circular pad (lily pads, floating leaves)
#   lobed       — irregular edges (Java Fern, Bolbitis)
#   spade       — broad rounded-spade (Anubias barteri, A. coffeefolia)
#   cordate     — heart-shaped (Red Root Floater, Limnobium)
#   pinnate     — fern-divided / lobed (Hygrophila pinnatifida)
#   bolbitis    — dark craggy pinnate frond (Bolbitis heudelotii)
#   starburst   — radial rosette (Eriocaulon, Blyxa)
#   four_leaf   — Marsilea clover (param lobes 1–4; submerged often 1–2)
#   fingered    — branched / trident-lobed (Java Fern Windelov, Trident)
#   downy       — short-internode 4-whorl stem cushion (Pogostemon helferi)
#   java_moss      — irregular tangled mat (Taxiphyllum barbieri)
#   christmas_moss — tiered triangular fronds (Vesicularia montagnei)
#   weeping_moss   — downward arching shoots (V. ferriei)
#   flame_moss     — upward helical twists (Taxiphyllum sp.)
#
# === Textural modifiers ===
# All builders accept an optional `modifiers` Dictionary with:
#   variegation: float  — 0..1, chance per voxel of renders white/cream
#   quilted: bool       — small per-voxel vertical jitter (Anubias coffeefolia)
#   wavy: bool          — sine offset along leaf width (Crypt wendtii ruffled)
#   tone_under: Color   — undercolor used at extreme leaf positions
#
# The voxel aesthetic is preserved: leaves are built from BoxMesh voxels
# arranged to approximate the shape. Dither volume comes from the palette
# quantize shader, not from transparency here.

extends RefCounted
class_name LeafShapes

const VOXEL_SIZE: float = 0.32

# Leaf-template cardinality guards (see "Data-only leaf templates" below).
# Plant clamps its leaf dimensions well inside these already; they exist so a
# future caller can't key the shared cache on an unbounded value.
const TEMPLATE_MAX_LENGTH: int = 24
const TEMPLATE_MAX_WIDTH: int = 8
const TEMPLATE_MAX_FINGERS: int = 8
const TEMPLATE_MAX_LOBES: int = 4
const TEMPLATE_SWAY_BUCKETS: int = 24
const TEMPLATE_FLATTEN_STEP: float = 0.05
const TEMPLATE_CACHE_LIMIT: int = 192
const TEMPLATE_KINDS := [
	"paddle", "ribbon", "lance", "needle", "oval", "lobed",
	"spade", "cordate", "pinnate", "bolbitis", "fingered", "four_leaf",
	"java_moss", "christmas_moss", "weeping_moss", "flame_moss", "feathery",
]

static var _template_cache: Dictionary = {}
static var _template_keys: Array[String] = []
static var _template_hits: int = 0
static var _template_misses: int = 0
static var _template_evictions: int = 0

# ---- Texture modifier helpers ----
# Apply variegation chance + tone_under venation + iridescent sheen overlay.
# tone_under_v can be a Color (used near leaf tip) or null (skip).
# iridescence in 0..1 — Bucephalandra purple/teal grazing-angle shift.
static func _modify_color(base: Color, t: float, varieg: float,
		tone_under_v: Variant, iridescence: float = 0.0) -> Color:
	var c: Color = base
	if varieg > 0.0:
		var margin: bool = t > 0.74
		var centre: bool = t > 0.32 and t < 0.58
		if (margin or centre) and randf() < varieg:
			c = c.lightened(0.38)
	if tone_under_v is Color and t > 0.85:
		var k: float = (t - 0.85) / 0.15
		c = c.lerp(tone_under_v, k * 0.35)
	if iridescence > 0.0:
		c = iridescent_shift(c, t, iridescence * 0.35)
	if c.v < 0.42 and randf() < 0.16:
		c = c.lightened(0.42)
	return c


# Apply quilted texture: tiny vertical jitter on the voxel position.
static func _quilt_offset(quilted: bool, idx: int) -> float:
	if not quilted:
		return 0.0
	# Deterministic per-voxel based on idx so the bumps don't shimmer.
	var phase: float = float(idx % 7) * 0.9 + float(idx % 3) * 0.3
	return sin(phase) * VOXEL_SIZE * 0.16


# VISUAL_TRUTH #278 — stalk cells at the blade base are half the cross-section.
static func _petiole_size(full: Vector3) -> Vector3:
	return Vector3(full.x * 0.5, full.y * 0.55, full.z * 0.5)


# VISUAL_TRUTH #294 — subtle midrib vein ridge on the underside of broad blades.
static func _append_underside_midrib(out: Array, center: Vector3, t: float) -> void:
	out.append(LeafVoxel.new(
		center + Vector3(0.0, 0.0, -VOXEL_SIZE * 0.18),
		Vector3(VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.24),
		t, true, false))


# Subtle alternating bites along ruffled margins (stays connected as one blade).
static func _ruffle_margin_offset(dx: int, row: int) -> float:
	if dx == 0:
		return 0.0
	var alt: float = 1.0 if (row + absi(dx)) % 2 == 0 else -1.0
	return alt * VOXEL_SIZE * 0.18


# Apply wavy edge: lateral offset on a leaf's edge voxel only.
static func _wave_x_offset(wavy: bool, dx: int, row: int) -> float:
	if not wavy:
		return 0.0
	return _ruffle_margin_offset(dx, row)


# ---- Data-only leaf templates ----
#
# `Plant._bake_leaf` reads exactly three things off each MeshInstance3D a
# builder returns: the local transform, the BoxMesh size and the material's
# albedo. A *template* is that data without the nodes — an immutable
# Array[LeafVoxel] for one leaf form at one quantized size, shared by every
# plant growing that form. The public builders below are thin wrappers that
# materialize a template into MeshInstance3D nodes, so the node path and the
# template path cannot drift apart.
#
# Color is stored as a recipe (`shade_t` / `midrib` / `modulated`), not a baked
# Color: the ramp and age fraction are live per-plant state and variegation is
# a per-leaf random roll, so folding them into the key would make the cache
# unbounded and freeze per-individual variation. The color is resolved at bake
# time instead.
#
# Forms with randomized geometry (round pads drop edge voxels, starburst tilts
# each blade, downy scatters) have no template and keep the node path.
class LeafVoxel extends RefCounted:
	# Local transform, relative to the leaf's transient transform holder.
	var xform: Transform3D = Transform3D.IDENTITY
	# Box dimensions, taken back off VoxelMat's mesh cache so the template
	# path and the node path agree to the last float.
	var size: Vector3 = Vector3(VOXEL_SIZE, VOXEL_SIZE, VOXEL_SIZE)
	# Position along the leaf (0 = base, 1 = tip) fed to `_leaf_color`.
	var shade_t: float = 0.0
	var midrib: bool = false
	# Whether the texture modifiers (variegation / undertone / iridescence)
	# apply. Structural voxels (fern rachis, clover stem) take the plain
	# ramp color, as they always have.
	var modulated: bool = true

	func _init(p_pos: Vector3, p_size: Vector3, p_shade_t: float,
			p_midrib: bool, p_modulated: bool = true) -> void:
		xform = Transform3D(Basis(), p_pos)
		size = VoxelMat.get_box(p_size).size
		shade_t = p_shade_t
		midrib = p_midrib
		modulated = p_modulated

	# Pre-boost color — what the builders hand to VoxelMat.make_foliage.
	func raw_color(ramp: Array, age_frac: float, mods: Dictionary) -> Color:
		var c: Color = LeafShapes._leaf_color(ramp, shade_t, age_frac, midrib)
		if not modulated:
			return c
		c = LeafShapes._modify_color(c, shade_t,
			float(mods.get("variegation", 0.0)),
			mods.get("tone_under", null),
			float(mods.get("iridescence", 0.0)))
		if bool(mods.get("quilted", false)):
			var bump: float = sin(shade_t * 18.0)
			if bump > 0.25:
				c = c.lightened(0.14)
			elif bump < -0.25:
				c = c.darkened(0.12)
		if bool(mods.get("wavy", false)) and sin(shade_t * PI * 3.0) > 0.55:
			c = c.lightened(0.12)
		if not midrib and shade_t > 0.22 and shade_t < 0.82 \
				and fmod(shade_t * 7.0, 1.0) < 0.16 \
				and float(mods.get("leaf_thickness", 0.0)) > 0.55:
			c = c.darkened(0.14)
		return c

	# The albedo `_bake_leaf` reads back off the foliage material.
	func base_color(ramp: Array, age_frac: float, mods: Dictionary) -> Color:
		return VoxelMat.boost_foliage_color(raw_color(ramp, age_frac, mods))


static func supports_template(kind: String) -> bool:
	return TEMPLATE_KINDS.has(kind)


# Fetch (building on first use) the shared template for one leaf form. The
# returned Array is owned by the cache — treat it as immutable.
static func get_leaf_template(kind: String, params: Dictionary = {}) -> Array:
	if not supports_template(kind):
		return []
	var norm: Dictionary = normalize_template_params(kind, params)
	var key: String = _template_key(kind, norm)
	var cached: Variant = _template_cache.get(key)
	if cached != null:
		_template_hits += 1
		return cached
	_template_misses += 1
	var built: Array = _build_template(kind, norm)
	_template_admit(key, built)
	return built


# Fold a caller's raw parameters onto the cache's grid: integers clamped,
# continuous values quantized. Exposed so a caller (or a test) can build the
# node path from exactly the parameters the template was keyed on.
static func normalize_template_params(kind: String, params: Dictionary) -> Dictionary:
	match kind:
		"paddle":
			return {
				"length": _tpl_len(params.get("length", 4)),
				"width": clampi(int(params.get("width", 2)), 1, TEMPLATE_MAX_WIDTH),
				"flatten": snappedf(
					clampf(float(params.get("flatten", 0.55)), 0.05, 1.0),
					TEMPLATE_FLATTEN_STEP),
				"quilted": bool(params.get("quilted", false)),
				"wavy": bool(params.get("wavy", false)),
			}
		"ribbon":
			return {
				"length": _tpl_len(params.get("length", 6)),
				"sway_bucket": _tpl_angle_bucket(float(params.get("sway_seed", 0.0))),
				"wavy": bool(params.get("wavy", false)),
			}
		"lance":
			return {
				"pair_index": posmod(int(params.get("pair_index", 0)), 2),
				"rise": clampi(int(params.get("rise", 0)), 0, LANCE_RISE_STEPS - 1),
				"blade_side": clampi(int(params.get("blade_side", 0)), -1, 1),
			}
		"needle":
			# culms=7 keeps the legacy decorative fan (crypt_parva / elodea /
			# eriocaulon). Hairgrass books culms=1 terete stems at the crown
			# (A07.4) and places them with golden-angle yaw in plant.gd.
			return {
				"length": _tpl_len(params.get("length", 4)),
				"culms": clampi(int(params.get("culms", 7)), 1, 9),
			}
		"lobed":
			return {"length": _tpl_len(params.get("length", 4))}
		"spade":
			return {
				"length": _tpl_len(params.get("length", 5)),
				"width": clampi(int(params.get("width", 3)), 1, TEMPLATE_MAX_WIDTH),
				"quilted": bool(params.get("quilted", false)),
				"wavy": bool(params.get("wavy", false)),
			}
		"cordate":
			return {
				"quilted": bool(params.get("quilted", false)),
				"wavy": bool(params.get("wavy", false)),
			}
		"pinnate", "bolbitis":
			return {
				"length": _tpl_len(params.get("length", 4)),
				"quilted": bool(params.get("quilted", false)),
			}
		"fingered":
			return {
				"length": _tpl_len(params.get("length", 5)),
				"fingers": clampi(int(params.get("fingers", 3)), 1, TEMPLATE_MAX_FINGERS),
				"quilted": bool(params.get("quilted", false)),
			}
		"four_leaf":
			# Marsilea heterophylly: submerged 1–2 lobes, emersed clover = 4.
			return {
				"lobes": clampi(int(params.get("lobes", 4)), 1, TEMPLATE_MAX_LOBES),
			}
		"java_moss", "christmas_moss", "weeping_moss", "flame_moss", "feathery":
			return {"length": _tpl_len(params.get("length", 4))}
	# "oval" is a fixed form with no geometry parameters.
	return {}


# Bounded-memory metrics for the smoke test and the perf HUD.
static func template_cache_stats() -> Dictionary:
	var voxels: int = 0
	for tpl in _template_cache.values():
		voxels += (tpl as Array).size()
	return {
		"size": _template_cache.size(),
		"limit": TEMPLATE_CACHE_LIMIT,
		"hits": _template_hits,
		"misses": _template_misses,
		"evictions": _template_evictions,
		"voxels": voxels,
	}


static func reset_template_cache() -> void:
	_template_cache.clear()
	_template_keys.clear()
	_template_hits = 0
	_template_misses = 0
	_template_evictions = 0


static func _tpl_len(v: Variant) -> int:
	return clampi(int(v), 1, TEMPLATE_MAX_LENGTH)


static func _tpl_angle_bucket(radians: float) -> int:
	if not is_finite(radians):
		return 0
	var turns: float = fposmod(radians, TAU) / TAU
	return posmod(int(round(turns * float(TEMPLATE_SWAY_BUCKETS))),
		TEMPLATE_SWAY_BUCKETS)


# Dictionary iteration follows insertion order, and normalize_template_params
# always inserts the same keys in the same order per kind, so this is stable.
static func _template_key(kind: String, norm: Dictionary) -> String:
	var key: String = kind
	for k in norm:
		key += "|%s" % [norm[k]]
	return key


static func _build_template(kind: String, n: Dictionary) -> Array:
	match kind:
		"paddle":
			return _template_paddle(n["length"], n["width"], n["flatten"],
				n["quilted"], n["wavy"])
		"ribbon":
			return _template_ribbon(n["length"],
				float(n["sway_bucket"]) / float(TEMPLATE_SWAY_BUCKETS) * TAU,
				n["wavy"])
		"lance":
			return _template_lance_pair(
				n["pair_index"], n["rise"], int(n["blade_side"]))
		"needle":
			return _template_needle(n["length"], int(n.get("culms", 7)))
		"oval":
			return _template_oval()
		"lobed":
			return _template_lobed(n["length"])
		"spade":
			return _template_spade(n["length"], n["width"], n["quilted"], n["wavy"])
		"cordate":
			return _template_cordate(n["quilted"], n["wavy"])
		"pinnate":
			return _template_pinnate(n["length"], n["quilted"])
		"bolbitis":
			return _template_bolbitis(n["length"], n["quilted"])
		"fingered":
			return _template_fingered(n["length"], n["fingers"], n["quilted"])
		"four_leaf":
			return _template_four_leaf(int(n["lobes"]))
		"java_moss":
			return _template_java_moss(n["length"])
		"christmas_moss":
			return _template_christmas_moss(n["length"])
		"weeping_moss":
			return _template_weeping_moss(n["length"])
		"flame_moss":
			return _template_flame_moss(n["length"])
		"feathery":
			return _template_feathery(n["length"])
	return []


static func _template_admit(key: String, tpl: Array) -> void:
	while _template_keys.size() >= TEMPLATE_CACHE_LIMIT:
		_template_cache.erase(_template_keys.pop_front())
		_template_evictions += 1
	_template_cache[key] = tpl
	_template_keys.append(key)


# Materialize a template into the MeshInstance3D nodes the public builders
# have always returned. Colors resolve here, in template order, so the
# variegation randf() sequence matches the pre-template builders exactly.
static func _nodes_from_template(tpl: Array, ramp: Array, age_frac: float,
		mods: Dictionary) -> Array:
	var nodes: Array = []
	for v in tpl:
		var lv: LeafVoxel = v
		var mi := MeshInstance3D.new()
		mi.mesh = VoxelMat.get_box(lv.size)
		var raw_color: Color = lv.raw_color(ramp, age_frac, mods)
		# The shared material cache is deliberately color-quantized. Preserve
		# the exact deterministic recipe alongside the render material so the
		# node bake and data-template bake cannot diverge based on whichever
		# nearby color first occupied a cache bucket.
		mi.set_meta("leaf_raw_color", raw_color)
		mi.set_meta("foliage_base_color", VoxelMat.boost_foliage_color(raw_color))
		mi.material_override = VoxelMat.make_foliage(raw_color)
		mi.transform = lv.xform
		nodes.append(mi)
	return nodes


# ---- Paddle leaf (rosette plants: Crypts, Swords) ----
# A flat, 2-3 voxel wide, 4-7 voxel tall pointed oval. Wider in the middle,
# tapering at both ends. The midrib (center column) catches light.
static func build_paddle(length: int, ramp: Array, age_frac: float,
		width: int = 2, flatten: float = 0.55, mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_paddle(length, width, flatten,
			bool(mods.get("quilted", false)), bool(mods.get("wavy", false))),
		ramp, age_frac, mods)


static func _template_paddle(length: int, width: int, flatten: float,
		quilted: bool, wavy: bool) -> Array:
	var out: Array = []
	for i in length:
		var t: float = float(i) / float(maxi(1, length - 1))
		# Width profile: diamond shape, widest at 40% of length.
		var profile: float = 1.0 - absf(t - 0.4) / 0.6
		profile = clampf(profile, 0.2, 1.0)
		var row_width: int = maxi(1, int(float(width) * profile))
		# Width two is the live rosette default. Rounding down previously
		# left only a midrib unless a row landed exactly at t = 0.4.
		if width == 2 and profile >= 0.62 and i > 0:
			row_width = 2
		var row_half: int = int(row_width / 2.0)
		# VISUAL_TRUTH #261 — arched droop: midrib row peaks, tips hang.
		var arch_y: float = sin(t * PI) * VOXEL_SIZE * 0.06
		for dx in range(-row_half, row_half + 1):
			var is_midrib: bool = dx == 0
			var sx: float = VOXEL_SIZE * lerpf(0.78, 0.96, profile)
			var sy: float = VOXEL_SIZE * 0.96
			var blade_thick: float = minf(flatten, 0.22)
			var sz: float = VOXEL_SIZE * (blade_thick if is_midrib else blade_thick * 0.78)
			# Tip voxels taper smoothly to a point.
			if i == length - 1:
				sx *= 0.50
				sy *= 0.78
				sz *= 0.62
			# Raised midrib ridge along the center column.
			var ridge_z: float = 0.0
			if is_midrib and t > 0.1 and t < 0.92:
				ridge_z = VOXEL_SIZE * 0.055
				sz *= 1.12
			var center := Vector3(
				float(dx) * VOXEL_SIZE * 0.65 + _wave_x_offset(wavy, dx, i) * 0.40,
				float(i) * VOXEL_SIZE * 0.79 + arch_y + _quilt_offset(quilted, i * 3 + dx) * 0.3,
				# Graceful arching cupped blade with gently drooping tip.
				VOXEL_SIZE * (0.10 * absf(float(dx)) - 0.14 * sin(t * PI) - 0.11 * t * t) + ridge_z,
			)
			# Narrow the petiole across the stalk, preserving its length.
			if i == 0:
				sx *= 0.5
			out.append(LeafVoxel.new(center, Vector3(sx, sy, sz), t, is_midrib))
			if is_midrib and length >= 4 and width >= 2 and t > 0.22 and t < 0.88:
				_append_underside_midrib(out, center, t)
	return out


# ---- Ribbon leaf (blade plants: Vallisneria, Sagittaria) ----
# Long, single-voxel wide strip with a slightly wider base and tapered tip.
# Gentle sinusoidal curve along its length for natural flowing look.
static func build_ribbon(length: int, ramp: Array, age_frac: float,
		sway_seed: float = 0.0, mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_ribbon(length, sway_seed, bool(mods.get("wavy", false))),
		ramp, age_frac, mods)


static func _template_ribbon(length: int, sway_seed: float, wavy: bool) -> Array:
	var out: Array = []
	for i in length:
		var t: float = float(i) / float(maxi(1, length - 1))
		# Slight width taper: base is 1.0, tip is 0.35.
		var width_factor: float = 1.0 - t * 0.65
		# Very tip is thin.
		if i >= length - 2:
			width_factor *= 0.55
		if i == length - 1:
			width_factor *= 0.7
		# Gentle S-curve along the blade.
		var curve_x: float = sin(t * PI + sway_seed) * VOXEL_SIZE * 0.4
		if wavy:
			curve_x += sin(float(i) * 0.55) * VOXEL_SIZE * 0.12
		# VISUAL_TRUTH #263 — quarter-twist down the strap + tip taper.
		var twist: float = t * TAU * 0.25
		var curve_z: float = sin(t * PI + sway_seed) * VOXEL_SIZE * 0.15
		var pos := Vector3(curve_x, float(i) * VOXEL_SIZE * 0.9, curve_z)
		var rv_sz := Vector3(
			VOXEL_SIZE * width_factor,
			VOXEL_SIZE * 1.0,
			VOXEL_SIZE * 0.4 * width_factor,
		)
		if i == 0:
			rv_sz = _petiole_size(rv_sz)
		var lv := LeafVoxel.new(
			pos,
			rv_sz,
			t, i < 2)
		lv.xform.basis = Basis(Vector3.UP, twist)
		out.append(lv)
	return out


# ---- Lance leaf (stem plants: Ludwigia, Rotala) ----
# Medium length, pointed at both ends, 2 voxels wide in the middle.
# These come in pairs (decussate phyllotaxis: each pair rotated 90°).
static func build_lance_pair(ramp: Array, age_frac: float,
		pair_index: int = 0, mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_lance_pair(pair_index, 0, 0),
		ramp, age_frac, mods)


# Upward tilt (radians) of a lance pair by how far up the stem it sits. Real
# stem plants (Rotala, Ludwigia, Hygrophila) hold their lower leaves out
# almost flat and their upper ones climbing toward the apex, so the top of a
# stem closes into a crown instead of every node being the same flat rung.
# Quantised so the template cache stays at a handful of entries.
const LANCE_RISE_STEPS: int = 3
const LANCE_RISE: Array[float] = [0.22, 0.55, 0.92]


static func _template_lance_pair(pair_index: int, rise: int = 0,
		blade_side: int = 0) -> Array:
	var out: Array = []
	var leaf_len: int = 4
	var yaw_offset: float = float(pair_index % 2) * PI * 0.5
	var up: float = LANCE_RISE[clampi(rise, 0, LANCE_RISE_STEPS - 1)]
	var sides: Array = [-1, 1] if blade_side == 0 else [blade_side]
	for side in sides:
		var angle: float = (0.0 if side < 0 else PI) + yaw_offset
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		# The blade leaves the node at `up` and arches back toward level near
		# its tip, the way a real leaf's weight bows it.
		for i in leaf_len:
			var t: float = float(i) / float(leaf_len - 1)
			var dist: float = (0.30 + float(i) * 0.56) * VOXEL_SIZE
			# VISUAL_TRUTH #261 — arch droop: climb at the base, sag toward the tip.
			var bow: float = sin(t * PI) * 0.26
			var seg_up: float = (up + 0.26) * (1.0 - 0.34 * t) - t * 0.22 + bow
			var tip: bool = i == leaf_len - 1
			var width: float = 0.42 if tip else (1.12 if i == 1 else (0.94 if i == 2 else 0.62))
			var base_pos: Vector3 = outward * (dist * cos(seg_up)) \
				+ Vector3.UP * (VOXEL_SIZE * 0.08 + dist * sin(seg_up))
			var lv_sz := Vector3(VOXEL_SIZE * (0.42 if tip else 0.78),
				VOXEL_SIZE * (0.22 if tip else 0.28),
				VOXEL_SIZE * width)
			if i == 0:
				lv_sz = _petiole_size(lv_sz)
			var lv := LeafVoxel.new(
				base_pos,
				lv_sz,
				t, i == 0)
			# Long axis (local X) along the blade: pitch it up, then yaw it out.
			lv.xform.basis = Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, seg_up)
			out.append(lv)
			# Raised midrib ridge row on the widest middle voxel.
			if i == 1:
				var ridge := LeafVoxel.new(
					base_pos + Vector3.UP * VOXEL_SIZE * 0.07,
					Vector3(VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.58),
					t, true)
				ridge.xform.basis = lv.xform.basis
				out.append(ridge)
	return out


# ---- Needle leaf (carpet plants: Hairgrass, Eleocharis) ----
# Very thin single-voxel blade, barely wider than a stem.
# culms=1 → one terete Eleocharis culm (A07.4); culms>1 → legacy fan tuft.
static func build_needle(length: int, ramp: Array, age_frac: float,
		culms: int = 7) -> Array:
	return _nodes_from_template(_template_needle(length, culms), ramp, age_frac, {})


static func _template_needle(length: int, culms: int = 7) -> Array:
	var out: Array = []
	# culms=1 is a single photosynthetic stem (true Eleocharis culm). Larger
	# counts keep the pre-A07.4 velvety fan used by non-hairgrass needle taxa.
	var count: int = clampi(culms, 1, 9)
	var fan: float = 0.0 if count <= 1 else 0.92
	var fan_bias: float = -fan * 0.5
	for k in count:
		var ang: float = 0.0 if count <= 1 \
			else fan_bias + float(k) / float(maxi(1, count - 1)) * fan * TAU
		var len_k: int = maxi(2, length + (0 if count <= 1 else (k % 3) - 1))
		for i in len_k:
			var t: float = float(i) / float(maxi(1, len_k - 1))
			var radius: float = float(i) * VOXEL_SIZE * (0.18 if count <= 1 else 0.24)
			var bow: float = sin(t * PI) * VOXEL_SIZE * (0.42 if count <= 1 else 0.48)
			var dir := Vector3(cos(ang), 0.0, sin(ang))
			var pos: Vector3 = dir * radius \
				+ Vector3(0.0, float(i) * VOXEL_SIZE * 0.68, 0.0) \
				+ dir * bow
			# Terete: round cross-section; fan blades stay slightly flatter.
			var bw: float = VOXEL_SIZE * lerpf(
				0.22 if count <= 1 else 0.24,
				0.12 if count <= 1 else 0.13, t)
			var tile := Vector3(bw, VOXEL_SIZE * (0.52 if count <= 1 else 0.56), bw)
			if i == 0:
				# Short basal sheath at the rhizome node.
				tile = _petiole_size(tile)
				if count <= 1:
					tile = Vector3(tile.x * 1.35, tile.y * 1.1, tile.z * 1.35)
			var lv := LeafVoxel.new(pos, tile, t, false, false)
			lv.xform.basis = Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, -bow * 2.2)
			out.append(lv)
	return out


# ---- Oval leaf (Anubias, Bucephalandra) ----
# Short, wide, rounded. 3 voxels wide, 3-4 tall. Thick and waxy-looking.
static func build_oval(ramp: Array, age_frac: float) -> Array:
	return _nodes_from_template(_template_oval(), ramp, age_frac, {})


static func _template_oval() -> Array:
	var out: Array = []
	# 3x4 grid with rounded corners (skip corners).
	var pattern: Array = [
		[0, 1, 0],
		[1, 1, 1],
		[1, 1, 1],
		[0, 1, 0],
	]
	for row in pattern.size():
		for col in pattern[row].size():
			if pattern[row][col] == 0:
				continue
			var t: float = float(row) / float(pattern.size() - 1)
			var col_centered: int = col - 1
			var is_tip: bool = row == pattern.size() - 1
			var oval_sz := Vector3(
				VOXEL_SIZE * (0.68 if is_tip else 0.85),
				VOXEL_SIZE * (0.62 if is_tip else 0.72),
				VOXEL_SIZE * (0.18 if is_tip else 0.22),
			)
			if row == 0 and col == 1:
				oval_sz = _petiole_size(oval_sz)
			var center := Vector3(
				(float(col) - 1.0) * VOXEL_SIZE * 0.7
					+ _ruffle_margin_offset(col_centered, row),
				float(row) * VOXEL_SIZE * 0.65,
				VOXEL_SIZE * (0.12 * absf(float(col) - 1.0) - 0.25 * sin(t * PI)),
			)
			out.append(LeafVoxel.new(
				center,
				oval_sz,
				t, col == 1, false))
			if col == 1 and row >= 1 and row < pattern.size() - 1:
				_append_underside_midrib(out, center, t)
	return out


# ---- Lobed leaf (Java Fern, Bolbitis) ----
# Irregular, wider than lance, with indentations that suggest lobes.
static func build_lobed(length: int, ramp: Array, age_frac: float) -> Array:
	return _nodes_from_template(_template_lobed(length), ramp, age_frac, {})


static func _template_lobed(length: int) -> Array:
	var out: Array = []
	for i in length:
		var t: float = float(i) / float(maxi(1, length - 1))
		# Width oscillates to create lobe effect.
		var lobe: float = 1.0 + sin(float(i) * 1.8) * 0.4
		var row_width: int = maxi(1, int(2.0 * lobe))
		var row_half: int = int(row_width / 2.0)
		for dx in range(-row_half, row_half + 1):
			var is_tip: bool = i == length - 1
			var lob_sz := Vector3(
				VOXEL_SIZE * (0.48 if is_tip else 0.76),
				VOXEL_SIZE * (0.72 if is_tip else 0.88),
				VOXEL_SIZE * (0.18 if is_tip else 0.22),
			)
			if i == 0 and dx == 0:
				lob_sz = _petiole_size(lob_sz)
			var center := Vector3(
				float(dx) * VOXEL_SIZE * 0.68,
				float(i) * VOXEL_SIZE * 0.78,
				VOXEL_SIZE * (0.10 * absf(float(dx)) - 0.28 * sin(t * PI) - 0.14 * t * t),
			)
			out.append(LeafVoxel.new(
				center,
				lob_sz,
				t, dx == 0, false))
			if dx == 0 and length >= 5 and t > 0.2 and t < 0.9:
				_append_underside_midrib(out, center, t)
	return out


# ---- Spade leaf (Anubias barteri, A. coffeefolia, sword-form epiphytes) ----
# Broad rounded-spade shape, 3-4 wide × 4-5 tall, plumper than oval, with
# a noticeable tip taper. Optional quilted texture for coffeefolia.
static func build_spade(ramp: Array, age_frac: float, length: int = 5,
		width: int = 3, mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_spade(length, width,
			bool(mods.get("quilted", false)), bool(mods.get("wavy", false))),
		ramp, age_frac, mods)


static func _template_spade(length: int, width: int, quilted: bool,
		wavy: bool) -> Array:
	var out: Array = []
	for row in length:
		var t: float = float(row) / float(maxi(1, length - 1))
		# Spade profile: narrow at base, wide at 60% height, taper to point.
		var profile: float
		if t < 0.20:
			profile = 0.45 + t * 1.75
		elif t < 0.65:
			profile = 0.85 + (t - 0.20) * 0.35
		else:
			profile = 1.05 - (t - 0.65) * 2.4
		var row_width: int = 1 if row == length - 1 else clampi(int(float(width) * profile), 1, width + 1)
		var row_half: int = int(float(row_width) / 2.0)
		for dx in range(-row_half, row_half + 1):
			var sy: float = VOXEL_SIZE * 0.87
			var sx: float = VOXEL_SIZE * 0.88
			var sz: float = VOXEL_SIZE * (0.24 if dx == 0 else 0.20)
			if row == 0:
				sx *= 0.50
			if row == length - 1:
				sy = VOXEL_SIZE * 0.76
				sx = VOXEL_SIZE * 0.48
				sz = VOXEL_SIZE * 0.18
			var center := Vector3(
				float(dx) * VOXEL_SIZE * 0.68 + _wave_x_offset(wavy, dx, row) * 0.42,
				float(row) * VOXEL_SIZE * 0.72 + _quilt_offset(quilted, row * 3 + dx) * 0.30,
				VOXEL_SIZE * (0.14 * absf(float(dx)) - 0.14 * sin(t * PI) - 0.10 * t * t),
			)
			out.append(LeafVoxel.new(
				center,
				Vector3(sx, sy, sz),
				t, dx == 0))
			if dx == 0 and length >= 4 and width >= 3 and t > 0.22 and t < 0.88:
				_append_underside_midrib(out, center, t)
	return out


# ---- Cordate (heart) leaf (Red Root Floater, Limnobium) ----
# Heart shape with a notch at the base, seven cells wide by six tall.
static func build_cordate(ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_cordate(bool(mods.get("quilted", false)),
			bool(mods.get("wavy", false))),
		ramp, age_frac, mods)


static func _template_cordate(quilted: bool, wavy: bool) -> Array:
	var out: Array = []
	# Petiole at the basal sinus, two rounded lobes, then a single tip.
	# The central vein runs to the apex with progressively lighter growth.
	const ROWS := [[-1, 1], [-2, -1, 0, 1, 2], [-3, -2, -1, 0, 1, 2, 3],
		[-2, -1, 0, 1, 2], [-1, 0, 1], [0]]
	for row in ROWS.size():
		var t := float(row) / float(ROWS.size() - 1)
		for dx: int in ROWS[row]:
			var edge := absf(float(dx))
			var tip := row == ROWS.size() - 1
			var x := float(dx) * VOXEL_SIZE * 0.64
			x += signf(float(dx)) * _wave_x_offset(wavy, dx, row) * 0.45
			var y := float(row) * VOXEL_SIZE * 0.54 + _quilt_offset(quilted, row * 3 + dx) * 0.35
			var z := VOXEL_SIZE * (edge * 0.10 - 0.22 * sin(t * PI) - 0.11 * t * t)
			var size := Vector3(0.52 if tip else 0.84, 0.70, 0.26 if dx == 0 else 0.21)
			out.append(LeafVoxel.new(Vector3(x, y, z), VOXEL_SIZE * size, t, dx == 0))
	return out


# ---- Pinnate / fern-divided leaf (Hygrophila pinnatifida, Bolbitis) ----
# A central rachis with paired leaflets branching off. Each leaflet shrinks
# toward the tip, giving the distinct fern silhouette.
static func build_pinnate(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_pinnate(length, bool(mods.get("quilted", false))),
		ramp, age_frac, mods)


static func _template_pinnate(length: int, quilted: bool) -> Array:
	var out: Array = []
	for i in length:
		var t: float = float(i) / float(maxi(1, length - 1))
		# Keep the arch shallow near the base so the first pair grows
		# directly from the stalk even on short, quilted fronds.
		var arch_z := -VOXEL_SIZE * (0.14 * sin(t * PI) + 0.08 * t * t)
		var y := float(i) * VOXEL_SIZE * 0.76 + _quilt_offset(quilted, i) * 0.28
		var rach_sz := Vector3(0.24, 0.90, 0.23) * VOXEL_SIZE
		if i == 0:
			rach_sz.x *= 0.58
		out.append(LeafVoxel.new(Vector3(0.0, y, arch_z), rach_sz, t, true, false))
		if i < 1 or i >= length - 1:
			continue
		var leaflet_len: int = clampi(int(round(3.0 - t * 2.2)), 1, 3)
		for side in [-1, 1]:
			# Stagger the opposite pinnae slightly. Sweep each pair toward
			# the tip and cup its margin without gaps at the rachis.
			for j in leaflet_len:
				var jt := float(j) / float(maxi(1, leaflet_len - 1))
				var pin_y := y + VOXEL_SIZE * (0.09 + float(side) * 0.055 + float(j) * 0.16)
				var pin_x := float(side) * VOXEL_SIZE * (0.32 + float(j) * 0.44)
				var pin_z := arch_z + VOXEL_SIZE * (0.10 * float(j) - 0.15 * jt * jt)
				var size := Vector3(lerpf(0.58, 0.42, jt), lerpf(0.38, 0.23, jt), 0.18)
				out.append(LeafVoxel.new(Vector3(pin_x, pin_y, pin_z), VOXEL_SIZE * size,
					minf(t + jt * 0.15, 1.0), j == 0))
	return out


# VISUAL_TRUTH #295 — dark craggy pinnate frond distinct from java-fern lance blades.
static func build_bolbitis(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_bolbitis(length, bool(mods.get("quilted", false))),
		ramp, age_frac, mods)


static func _template_bolbitis(length: int, quilted: bool) -> Array:
	var out: Array = []
	for i in length:
		var t: float = float(i) / float(maxi(1, length - 1))
		var arch_z: float = -sin(t * PI) * VOXEL_SIZE * 0.28 - t * t * VOXEL_SIZE * 0.12
		var crag_x: float = sin(float(i) * 2.31 + 0.4) * VOXEL_SIZE * 0.28
		var crag_z: float = cos(float(i) * 1.73) * VOXEL_SIZE * 0.16
		var rach_sz := Vector3(VOXEL_SIZE * 0.20, VOXEL_SIZE * 0.84, VOXEL_SIZE * 0.18)
		if i == 0:
			rach_sz = _petiole_size(rach_sz)
		out.append(LeafVoxel.new(
			Vector3(
				crag_x * 0.35,
				float(i) * VOXEL_SIZE * 0.72 + _quilt_offset(quilted, i),
				arch_z + crag_z * 0.45,
			),
			rach_sz,
			t, true, false))
		if i < 1 or i >= length - 1:
			continue
		var leaflet_len: int = clampi(3 - int(t * 2.0), 1, 2)
		for side in [-1, 1]:
			for j in leaflet_len:
				if (i * 3 + j + side) % 5 == 0:
					continue
				var jag: float = sin(float(i + j) * 1.9) * VOXEL_SIZE * 0.14
				out.append(LeafVoxel.new(
					Vector3(
						float(side) * (VOXEL_SIZE * 0.44 + float(j) * VOXEL_SIZE * 0.46) + jag,
						float(i) * VOXEL_SIZE * 0.72 + float(j) * VOXEL_SIZE * 0.10
							+ _quilt_offset(quilted, i + j) * 0.35,
						arch_z + crag_z * 0.75 + float(j) * VOXEL_SIZE * 0.06,
					),
					Vector3(
						VOXEL_SIZE * 0.48,
						VOXEL_SIZE * 0.26,
						VOXEL_SIZE * 0.16,
					),
					t, j == 0))
	return out


# ---- Starburst rosette (Eriocaulon, Blyxa) ----
# Many narrow blades radiating from a central crown.
static func build_starburst(blades: int, blade_len: int, ramp: Array,
		age_frac: float, mods: Dictionary = {}) -> Array:
	var nodes: Array = []
	var varieg: float = float(mods.get("variegation", 0.0))
	var iridescence: float = float(mods.get("iridescence", 0.0))
	var tone_under_v: Variant = mods.get("tone_under", null)
	for b in blades:
		var angle: float = float(b) / float(maxi(1, blades)) * TAU + randf_range(-0.08, 0.08)
		var tilt: float = randf_range(0.22, 0.58) * PI * 0.5
		for j in blade_len:
			var t: float = float(j) / float(maxi(1, blade_len - 1))
			var c: Color = _modify_color(
				_leaf_color(ramp, t, age_frac, false), t, varieg, tone_under_v, iridescence)
			var mi := MeshInstance3D.new()
			var w: float = (1.0 - t * 0.58) * VOXEL_SIZE * 0.30
			mi.mesh = VoxelMat.get_box(Vector3(w, VOXEL_SIZE * 0.72, w * 0.55))
			mi.material_override = VoxelMat.make_foliage(c)
			var r: float = float(j) * VOXEL_SIZE * 0.56
			var droop: float = t * t * VOXEL_SIZE * 0.48
			mi.position = Vector3(
				cos(angle) * r * cos(tilt),
				maxf(0.02, sin(tilt) * r - droop),
				sin(angle) * r * cos(tilt),
			)
			var seg_pitch: float = (PI * 0.5 - tilt) + t * 0.42
			mi.basis = Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, -seg_pitch)
			nodes.append(mi)
	return nodes


# ---- Four-leaf clover (Marsilea hirsuta) ----
# `lobes` 1–4: submerged Marsilea is usually 1 (spatulate) or 2; emersed
# trade-name clover is 4. Hydrocotyle still defaults to 4 until I08.4.
static func build_four_leaf(ramp: Array, age_frac: float,
		mods: Dictionary = {}, lobes: int = 4) -> Array:
	return _nodes_from_template(
		_template_four_leaf(clampi(lobes, 1, TEMPLATE_MAX_LOBES)),
		ramp, age_frac, mods)


static func _template_four_leaf(lobes: int = 4) -> Array:
	var out: Array = []
	var n: int = clampi(lobes, 1, TEMPLATE_MAX_LOBES)
	# Slender vertical petiole.
	out.append(LeafVoxel.new(
		Vector3.ZERO,
		Vector3(VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.62, VOXEL_SIZE * 0.16),
		0.0, true, false))
	if n == 1:
		# Undivided spatulate leaflet (typical submerged Marsilea).
		var single := LeafVoxel.new(
			Vector3(0.0, VOXEL_SIZE * 0.56, VOXEL_SIZE * 0.10),
			Vector3(VOXEL_SIZE * 0.78, VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.68),
			1.0, false)
		single.xform.basis = Basis(Vector3.BACK, 0.18)
		out.append(single)
		return out
	# 2–4 cupped leaflets evenly around the petiole tip.
	var step: float = TAU / float(n)
	var spread: float = VOXEL_SIZE * (0.42 if n == 2 else 0.50)
	var leaflet_w: float = VOXEL_SIZE * (0.64 if n == 2 else 0.56)
	var leaflet_d: float = VOXEL_SIZE * (0.58 if n == 2 else 0.52)
	for i in n:
		var angle: float = float(i) * step
		var lv := LeafVoxel.new(
			Vector3(
				cos(angle) * spread,
				VOXEL_SIZE * 0.56,
				sin(angle) * spread,
			),
			Vector3(leaflet_w, VOXEL_SIZE * 0.14, leaflet_d),
			1.0, false)
		lv.xform.basis = Basis(Vector3.UP, -angle) * Basis(Vector3.BACK, 0.14)
		out.append(lv)
	return out


# ---- Fingered / Windelov tips (Java fern Windelov, Trident, Bolbitis) ----
static func build_fingered(length: int, ramp: Array, age_frac: float,
		fingers: int = 3, mods: Dictionary = {}) -> Array:
	return _nodes_from_template(
		_template_fingered(length, fingers, bool(mods.get("quilted", false))),
		ramp, age_frac, mods)


static func _template_fingered(length: int, fingers: int, quilted: bool) -> Array:
	var out: Array = []
	var base_len: int = int(length * 0.65)
	for i in base_len:
		var t: float = float(i) / float(maxi(1, length - 1))
		var arch_z: float = -sin(t * PI) * VOXEL_SIZE * 0.34 - t * t * VOXEL_SIZE * 0.12
		var b_sz := Vector3(
			VOXEL_SIZE * lerpf(0.46, 0.72, t),
			VOXEL_SIZE * 0.90,
			VOXEL_SIZE * 0.18)
		if i == 0:
			b_sz = _petiole_size(b_sz)
		out.append(LeafVoxel.new(
			Vector3(0.0, float(i) * VOXEL_SIZE * 0.78
				+ _quilt_offset(quilted, i), arch_z),
			b_sz,
			t, true))
	var tip_start_y: float = float(base_len) * VOXEL_SIZE * 0.78
	var tip_t: float = float(base_len) / float(maxi(1, length - 1))
	var tip_start_z: float = -sin(tip_t * PI) * VOXEL_SIZE * 0.34 - tip_t * tip_t * VOXEL_SIZE * 0.12
	for f in fingers:
		var rel: float = float(f) / float(maxi(1, fingers - 1)) - 0.5
		var fang: float = rel * 0.92
		var finger_len: int = length - base_len
		for j in finger_len:
			var t2: float = float(base_len + j) / float(maxi(1, length - 1))
			var r: float = float(j) * VOXEL_SIZE * 0.70
			var droop_z: float = tip_start_z - float(j + 1) * VOXEL_SIZE * 0.14
			var flv := LeafVoxel.new(
				Vector3(
					sin(fang) * r,
					tip_start_y + cos(fang) * r,
					droop_z,
				),
				Vector3(VOXEL_SIZE * 0.30, VOXEL_SIZE * 0.74, VOXEL_SIZE * 0.14),
				t2, false)
			flv.xform.basis = Basis(Vector3.BACK, -fang * 0.55)
			out.append(flv)
	return out



# ---- Moss architectures (VISUAL_TRUTH #271 + PA-B09 java mat) ----

static func build_java_moss(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_java_moss(length), ramp, age_frac, mods)


static func _template_java_moss(length: int) -> Array:
	# Irregular tangled mat: short multi-tip strands with opportunistic yaw —
	# Taxiphyllum barbieri, not a ordered fern pinnate frond.
	var out: Array = []
	var tips: int = clampi(3 + length, 4, 8)
	var steps: int = clampi(length, 3, 6)
	for t_i in tips:
		var yaw: float = TAU * float(t_i) / float(tips) + float(t_i * 17 % 7) * 0.21
		var pitch: float = lerpf(-0.35, 0.55, float((t_i * 13) % 5) / 4.0)
		var len_s: int = maxi(2, steps - (t_i % 3))
		for j in len_s:
			var bt: float = float(j) / float(maxi(1, len_s - 1))
			var along: float = float(j) * VOXEL_SIZE * 0.34
			var lift: float = float(j) * VOXEL_SIZE * pitch * 0.42 \
				+ sin(bt * PI) * VOXEL_SIZE * 0.10
			var sway: float = sin(float(t_i) + bt * 2.4) * VOXEL_SIZE * 0.12
			var dir := Vector3(cos(yaw), 0.0, sin(yaw))
			var side := Vector3(-sin(yaw), 0.0, cos(yaw))
			var w: float = VOXEL_SIZE * lerpf(0.22, 0.14, bt)
			var pos: Vector3 = dir * along + side * sway + Vector3(0.0, lift, 0.0)
			var lv := LeafVoxel.new(
				pos,
				Vector3(w, VOXEL_SIZE * 0.28, w * 0.9),
				bt, j == 0)
			lv.xform.basis = Basis(Vector3.UP, -yaw) * Basis(Vector3.BACK, pitch * 0.35)
			out.append(lv)
			# Occasional lateral bifurcate for tangled densify.
			if j >= 1 and (t_i + j) % 3 == 0:
				var fork: float = 1.0 if (t_i % 2) == 0 else -1.0
				var fpos: Vector3 = pos + side * fork * VOXEL_SIZE * 0.20 \
					+ Vector3(0.0, VOXEL_SIZE * 0.06, 0.0)
				var flv := LeafVoxel.new(
					fpos,
					Vector3(w * 0.85, VOXEL_SIZE * 0.22, w * 0.85),
					minf(bt + 0.12, 1.0), false)
				flv.xform.basis = Basis(Vector3.UP, -yaw + fork * 0.55) \
					* Basis(Vector3.BACK, pitch * 0.2)
				out.append(flv)
	return out



static func build_christmas_moss(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_christmas_moss(length), ramp, age_frac, mods)


static func _template_christmas_moss(length: int) -> Array:
	var out: Array = []
	var tiers: int = clampi(length, 3, 6)
	for tier in tiers:
		var t: float = float(tier) / float(maxi(1, tiers - 1))
		var tier_y: float = float(tier) * VOXEL_SIZE * 0.50
		out.append(LeafVoxel.new(
			Vector3(0.0, tier_y, 0.0),
			Vector3(VOXEL_SIZE * 0.20, VOXEL_SIZE * 0.46, VOXEL_SIZE * 0.20),
			t, true, false))
		var branch_n: int = clampi(1 + tier, 1, 3)
		for b in branch_n:
			var yaw: float = TAU * float(b) / float(branch_n) + float(tier) * 0.38
			var branch_len: int = maxi(2, 4 - int(t * 2.0))
			for j in branch_len:
				var bt: float = float(j) / float(maxi(1, branch_len - 1))
				var along: float = float(j) * VOXEL_SIZE * 0.36
				var droop: float = bt * VOXEL_SIZE * 0.18
				var dir := Vector3(cos(yaw), 0.0, sin(yaw))
				var tri: float = (1.0 - bt * 0.72) * VOXEL_SIZE * 0.30
				out.append(LeafVoxel.new(
					dir * along + Vector3(0.0, tier_y - droop, 0.0),
					Vector3(tri, VOXEL_SIZE * 0.20, tri * 0.82),
					clampf(t + bt * 0.25, 0.0, 1.0), j == 0))
	return out


static func build_weeping_moss(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_weeping_moss(length), ramp, age_frac, mods)


static func _template_weeping_moss(length: int) -> Array:
	var out: Array = []
	var strands: int = 5
	var strand_len: int = clampi(length, 3, 8)
	for s in strands:
		var ang: float = TAU * float(s) / float(strands)
		var len_s: int = maxi(3, strand_len + (s % 2) - 1)
		for i in len_s:
			var t: float = float(i) / float(maxi(1, len_s - 1))
			var hang: float = -float(i) * VOXEL_SIZE * 0.44
			var arch: float = sin(t * PI) * VOXEL_SIZE * 0.62
			var reach: float = float(i) * VOXEL_SIZE * 0.30
			var pos := Vector3(
				cos(ang) * reach,
				hang - arch + VOXEL_SIZE * 0.24,
				sin(ang) * reach,
			)
			var w: float = VOXEL_SIZE * (0.24 - t * 0.07)
			out.append(LeafVoxel.new(
				pos,
				Vector3(w, VOXEL_SIZE * 0.36, w),
				t, i == 0))
	return out


static func build_flame_moss(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_flame_moss(length), ramp, age_frac, mods)


static func _template_flame_moss(length: int) -> Array:
	var out: Array = []
	var strands: int = 4
	var steps: int = clampi(length, 3, 7)
	for s in strands:
		var phase: float = TAU * float(s) / float(strands)
		for i in steps:
			var t: float = float(i) / float(maxi(1, steps - 1))
			var helix: float = phase + t * TAU * 1.4
			var radius: float = VOXEL_SIZE * (0.20 + (1.0 - t) * 0.10)
			var pos := Vector3(
				cos(helix) * radius,
				float(i) * VOXEL_SIZE * 0.46,
				sin(helix) * radius,
			)
			var w: float = VOXEL_SIZE * (0.22 - t * 0.06)
			var lv := LeafVoxel.new(
				pos,
				Vector3(w, VOXEL_SIZE * 0.38, w),
				t, i == 0)
			lv.xform.basis = Basis(Vector3.UP, helix)
			out.append(lv)
	return out


# ---- Feathery whorled fan (Cabomba, Limnophila, Myriophyllum) ----
# Radiating fine needle-fronds arranged in a lush circular whorl around a
# slender stem node, curving gently upward at the tips like real fanwort.
static func build_feathery(length: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	return _nodes_from_template(_template_feathery(length), ramp, age_frac, mods)


static func _template_feathery(length: int) -> Array:
	var out: Array = []
	var fronds: int = 6
	var steps: int = clampi(length, 2, 5)
	for f in fronds:
		var ang: float = TAU * float(f) / float(fronds)
		var tier_y: float = (0.14 if f % 2 == 0 else -0.10) * VOXEL_SIZE
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-sin(ang), 0.0, cos(ang))
		for s in steps:
			var t: float = float(s + 1) / float(steps)
			var reach: float = (0.26 + float(s) * 0.42) * VOXEL_SIZE
			var lift: float = tier_y + (0.16 + sin(t * PI * 0.80) * 0.42) * VOXEL_SIZE
			var w: float = VOXEL_SIZE * lerpf(0.28, 0.18, t)
			var seg_len: float = VOXEL_SIZE * lerpf(0.52, 0.38, t)
			var pos: Vector3 = dir * reach + Vector3(0.0, lift, 0.0)
			var lv := LeafVoxel.new(pos, Vector3(seg_len, w, w), t, s == 0)
			lv.xform.basis = Basis(Vector3.UP, -ang) * Basis(Vector3.BACK, 0.38 - t * 0.24)
			out.append(lv)
			# Bifurcated fine pinnules on outer steps for lush Cabomba / Limnophila plume.
			if s >= 1:
				for fork in [-1, 1]:
					var fpos: Vector3 = pos + side * (float(fork) * VOXEL_SIZE * (0.22 + t * 0.14)) \
						+ Vector3(0.0, VOXEL_SIZE * (0.14 if fork > 0 else -0.08), 0.0)
					var flv := LeafVoxel.new(
						fpos,
						Vector3(seg_len * 0.86, w * 0.90, w * 0.90),
						minf(t + 0.12, 1.0), false)
					flv.xform.basis = Basis(Vector3.UP, -ang + float(fork) * 0.44) \
						* Basis(Vector3.BACK, 0.32 if fork > 0 else 0.08)
					out.append(flv)
	return out


# ---- Downy / Pogostemon helferi ("Downoi" short-internode whorl) ----
# Lamiaceae stem plant: solid 4-angled stub + dense whorl of ~4 linear–
# lanceolate crinkled leaves. Stacked short internodes read as a cushion
# crown — not a basal crypt-style star rosette. Strong light keeps
# internodes compact and margins bullate; low light stretches + smooths.
static func build_downy(ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	var nodes: Array = []
	var varieg: float = float(mods.get("variegation", 0.0))
	var iridescence: float = float(mods.get("iridescence", 0.0))
	var tone_under_v: Variant = mods.get("tone_under", null)
	var quilted: bool = bool(mods.get("quilted", false))
	var wavy: bool = bool(mods.get("wavy", false)) \
		or bool(mods.get("wavy_edges", false))
	# 0 = strong light (compact + crinkled); 1 = shaded (stretch + smooth).
	var etio: float = clampf(float(mods.get("etiolation", 0.0)), 0.0, 1.0)
	if mods.has("light"):
		var light_f: float = clampf(float(mods.get("light", 0.5)), 0.0, 1.0)
		etio = maxf(etio, 1.0 - light_f)
	var whorl_n: int = clampi(int(mods.get("whorl_count", 4)), 3, 6)
	var phase: float = float(mods.get("whorl_phase", 0.0))
	# Crinkle / bullate amplitude from quilted + wavy; etiolation damps it.
	var crinkle: float = 0.18
	if quilted:
		crinkle += 0.30
	if wavy:
		crinkle += 0.24
	crinkle *= lerpf(1.0, 0.22, etio)
	var internode_h: float = VOXEL_SIZE * lerpf(0.38, 1.05, etio)
	# Square (4-angled) stem stub — diamond in plan vs round generic stems.
	var stem_color: Color = ramp[1] if ramp.size() > 1 else Color8(48, 72, 36)
	stem_color = stem_color.darkened(0.18)
	var stem := MeshInstance3D.new()
	stem.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * 0.20, internode_h, VOXEL_SIZE * 0.20))
	stem.material_override = VoxelMat.make_foliage(stem_color)
	stem.position = Vector3(0.0, internode_h * 0.5, 0.0)
	stem.basis = Basis(Vector3.UP, PI * 0.25)
	nodes.append(stem)
	# Whorl of linear–lanceolate blades with crenate / bullate margins.
	var segs: int = 3 if crinkle > 0.32 else 2
	var crown_y: float = internode_h * 0.92
	for i in whorl_n:
		var angle: float = phase + float(i) / float(whorl_n) * TAU
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		for s in segs:
			var t: float = float(s + 1) / float(segs)
			var c: Color = _modify_color(
				_leaf_color(ramp, lerpf(0.28, 0.95, t), age_frac, s == 0),
				t, varieg, tone_under_v, iridescence)
			var mi := MeshInstance3D.new()
			var blade_w: float = VOXEL_SIZE * lerpf(0.30, 0.18, t)
			var blade_len: float = VOXEL_SIZE * lerpf(0.40, 0.34, t)
			mi.mesh = VoxelMat.get_box(Vector3(blade_len, VOXEL_SIZE * 0.12, blade_w))
			mi.material_override = VoxelMat.make_foliage(c)
			var reach: float = VOXEL_SIZE * (0.16 + float(s) * 0.36)
			var wave_lat: float = 0.0
			if wavy or crinkle > 0.25:
				wave_lat = sin(t * PI * 2.0 + float(i) * 0.9) \
					* VOXEL_SIZE * crinkle * 0.55
			var quilt_y: float = 0.0
			if quilted:
				quilt_y = _quilt_offset(true, i * 7 + s) * crinkle * 1.6
			var crinkle_y: float = (
				sin(t * PI) * crinkle * 0.55
				+ (0.08 if (i + s) % 2 == 0 else -0.06) * crinkle
			) * VOXEL_SIZE + quilt_y
			var side := Vector3(-sin(angle), 0.0, cos(angle))
			mi.position = dir * reach + side * wave_lat \
				+ Vector3(0.0, crown_y + crinkle_y, 0.0)
			var pitch: float = 0.10 - t * 0.18 + crinkle * 0.12 \
				* (1.0 if (i % 2) == 0 else -0.6)
			var roll: float = crinkle * (0.55 if (i + s) % 2 == 0 else -0.55)
			mi.basis = Basis(Vector3.UP, -angle) \
				* Basis(Vector3.BACK, pitch) \
				* Basis(Vector3.RIGHT, roll)
			nodes.append(mi)
	return nodes


# ---- Round pad (lily pads, surface floaters) ----
static func build_round_pad(radius: int, ramp: Array, age_frac: float,
		mods: Dictionary = {}) -> Array:
	var nodes: Array = []
	var varieg: float = float(mods.get("variegation", 0.0))
	var iridescence: float = float(mods.get("iridescence", 0.0))
	var tone_under_v: Variant = mods.get("tone_under", null)
	var r2: int = radius * radius
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			if dx * dx + dz * dz > r2:
				continue
			var t: float = sqrt(float(dx * dx + dz * dz)) / float(radius)
			# At radius one the four edge voxels are the entire blade.
			# Eroding one moves the center of a tilted pad off its stem.
			if radius > 1 and t > 0.85 and randf() < 0.3:
				continue
			var color: Color = _modify_color(
				_leaf_color(ramp, 1.0 - t, age_frac, false), 1.0 - t, varieg, tone_under_v, iridescence)
			var mi := MeshInstance3D.new()
			mi.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.84, VOXEL_SIZE * 0.15, VOXEL_SIZE * 0.84))
			mi.material_override = VoxelMat.make_foliage(color)
			mi.position = Vector3(
				float(dx) * VOXEL_SIZE * 0.72,
				t * t * VOXEL_SIZE * 0.14,
				float(dz) * VOXEL_SIZE * 0.72,
			)
			nodes.append(mi)
	return nodes


# ---- Root system ----
# Downward-branching root voxels anchoring the plant into the substrate.
static func build_roots(count: int, ramp: Array, depth: float = 1.0) -> Array:
	var nodes: Array = []
	var root_color: Color = ramp[0] if ramp.size() > 0 else Color8(60, 45, 30)
	var root_light: Color = ramp[1] if ramp.size() > 1 else Color8(80, 60, 40)
	for i in count:
		# Each root meanders gently downward and outward like a real rhizoid.
		var base_angle: float = float(i) / float(maxi(1, count)) * TAU
		var r_len: int = maxi(2, int(depth / VOXEL_SIZE))
		for j in r_len:
			var t: float = float(j) / float(r_len)
			var angle: float = base_angle + sin(t * 3.8 + float(i) * 1.7) * 0.26
			var spread: float = t * VOXEL_SIZE * 1.6
			var mi := MeshInstance3D.new()
			var taper: float = 1.0 - t * 0.55
			mi.mesh = VoxelMat.get_box(Vector3(
				VOXEL_SIZE * 0.22 * taper,
				VOXEL_SIZE * 0.72,
				VOXEL_SIZE * 0.22 * taper,
			))
			mi.material_override = VoxelMat.make_foliage(
				root_color.lerp(root_light, t * 0.35))
			mi.position = Vector3(
				cos(angle) * spread,
				-float(j) * VOXEL_SIZE * 0.58,
				sin(angle) * spread,
			)
			mi.rotation = Vector3(sin(angle) * 0.22, 0.0, -cos(angle) * 0.22)
			nodes.append(mi)
	return nodes


# ---- Runner stolon ----
# Descriptor factory for arched pale stolons (PA-B06 / A47). Live plants bake
# these into a VoxelBatch — do not leave long-lived MeshInstance3D chains.
# Each entry: {xform: Transform3D (size in basis), color: Color, is_tip: bool}.
static func describe_runner(start: Vector3, end: Vector3, color: Color,
		include_tips: bool = true, arch_scale: float = 1.0) -> Array:
	var out: Array = []
	var dir: Vector3 = end - start
	var dist: float = dir.length()
	if dist < 0.01:
		return out
	var pale: Color = color.lightened(0.32)
	var steps: int = maxi(2, int(dist / (VOXEL_SIZE * 0.52)))
	var yaw: float = atan2(dir.x, dir.z)
	var seg_len: float = (dist / float(maxi(1, steps - 1))) * 1.08
	var seg_size := Vector3(
		VOXEL_SIZE * 0.11, VOXEL_SIZE * 0.08, maxf(VOXEL_SIZE * 0.22, seg_len))
	var arch_k: float = maxf(0.0, arch_scale)
	for i in steps:
		var t: float = float(i) / float(maxi(1, steps - 1))
		var arch_y: float = sin(t * PI) * VOXEL_SIZE * 0.22 * arch_k
		var pos: Vector3 = start.lerp(end, t) + Vector3(0.0, arch_y, 0.0)
		var basis := Basis(Vector3.UP, yaw).scaled(seg_size)
		out.append({
			"xform": Transform3D(basis, pos),
			"color": pale,
			"is_tip": false,
			"arch_y": arch_y,
		})
	if include_tips:
		var tip_size := Vector3(VOXEL_SIZE * 0.14, VOXEL_SIZE * 0.32, VOXEL_SIZE * 0.08)
		var tip_col := Color(0.38, 0.68, 0.34)
		for side in [-1.0, 1.0]:
			var tip_pos: Vector3 = end + Vector3(
				side * VOXEL_SIZE * 0.08, VOXEL_SIZE * 0.18, 0.0)
			var tip_basis := Basis.from_euler(Vector3(0.0, yaw, -side * 0.38)).scaled(tip_size)
			out.append({
				"xform": Transform3D(tip_basis, tip_pos),
				"color": tip_col,
				"is_tip": true,
				"arch_y": 0.0,
			})
	return out


# Continuous arched stolon connecting parent to a two-leaf daughter plantlet.
# Template / inspect path — prefer describe_runner + VoxelBatch for live plants.
static func build_runner(start: Vector3, end: Vector3, color: Color) -> Array:
	var nodes: Array = []
	for desc in describe_runner(start, end, color, true):
		var mi := MeshInstance3D.new()
		var xform: Transform3D = desc["xform"]
		var size := Vector3(
			xform.basis.x.length(), xform.basis.y.length(), xform.basis.z.length())
		mi.mesh = VoxelMat.get_box(size)
		mi.material_override = VoxelMat.make_foliage(desc["color"] as Color)
		mi.position = xform.origin
		var unscaled := xform.basis.orthonormalized()
		mi.basis = unscaled
		nodes.append(mi)
	return nodes


# ---- Flower bud ----
# Compact three-lobed cluster that will later open into petals. The low lobe
# overlaps the calyx so the silhouette remains connected at pixel distance.
static func build_bud(color: Color) -> Array:
	var nodes: Array = []
	for spec in [
		[Vector3(0.0, VOXEL_SIZE * 0.10, 0.0), Vector3(0.46, 0.50, 0.46)],
		[Vector3(-VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.02, 0.0), Vector3(0.28, 0.34, 0.32)],
		[Vector3(VOXEL_SIZE * 0.18, VOXEL_SIZE * 0.02, 0.0), Vector3(0.28, 0.34, 0.32)],
	]:
		var lobe := MeshInstance3D.new()
		lobe.mesh = VoxelMat.get_box(VOXEL_SIZE * spec[1] * 1.12)
		lobe.material_override = VoxelMat.make_flower_foliage(
			color if spec[0].y > VOXEL_SIZE * 0.05 else color.darkened(0.15))
		lobe.position = spec[0]
		nodes.append(lobe)
	return nodes


# Green neck shared by buds, open blooms, and pods. Width matches a tapered
# stem tip so the bloom reads as a continuation, not a cube on a wire.
# ---- Flower proportions ----
# Blooms were reading as separate magenta objects sitting near the plant
# rather than as a detail on its tip: at ~1.1 voxels across, an open flower
# was wider than the stem carrying it. These shrink the bloom to roughly a
# third of a voxel wide so it nests into the tip silhouette.
#
# Petal spread is the load-bearing one — it sets how far petals travel from
# the centre, i.e. how "detached" the bloom looks when fully open.
const FLOWER_CENTER: float = 0.19
const FLOWER_PETAL_W: float = 0.18
# Petals need real body: at 0.09 the bloom rendered as a flat pink bar laid
# across the stem top rather than a flower.
const FLOWER_PETAL_H: float = 0.13
const FLOWER_PETAL_D: float = 0.15
# Spread is the "detached" dial. 0.14 keeps petals overlapping the stem
# silhouette instead of cantilevering past it.
const FLOWER_PETAL_SPREAD: float = 0.14
# Tilt petals up at their outer edge so the open bloom reads as a shallow cup
# (a ring of raised tips) instead of a straight horizontal line.
const FLOWER_PETAL_TILT: float = 0.34


static func build_flower_attachment(color: Color, silhouette: String = "default") -> Array:
	var nodes: Array = []
	var column_neck: bool = silhouette == "crypt"
	var pedicel_h: float = 0.62 if silhouette == "spike" else (0.70 if column_neck else 0.48)
	var pedicel_w: float = 0.38 if silhouette == "spike" else (0.52 if column_neck else 0.34)
	var pedicel := MeshInstance3D.new()
	pedicel.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * pedicel_w, VOXEL_SIZE * pedicel_h, VOXEL_SIZE * pedicel_w))
	pedicel.material_override = VoxelMat.make_flower_foliage(color.darkened(0.10))
	pedicel.position = Vector3(0.0, -VOXEL_SIZE * pedicel_h * 0.38, 0.0)
	nodes.append(pedicel)
	var calyx := MeshInstance3D.new()
	var calyx_w: float = 0.58 if column_neck else 0.42
	calyx.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * calyx_w, VOXEL_SIZE * 0.22, VOXEL_SIZE * calyx_w))
	calyx.material_override = VoxelMat.make_flower_foliage(color)
	calyx.position = Vector3(0.0, VOXEL_SIZE * 0.02, 0.0)
	nodes.append(calyx)
	return nodes


# ---- Open flower ----
# Compact tip cluster — petals hug the pistil so the bloom reads as a bud
# opening on the stem tip, not a ring of floating candy boxes.
static func build_flower(petal_color: Color, center_color: Color,
		n_petals: int = 5, open_frac: float = 1.0) -> Array:
	var nodes: Array = []
	n_petals = clampi(n_petals, 4, 6)
	petal_color.s = minf(petal_color.s + 0.28, 1.0)
	petal_color.v = minf(maxf(petal_color.v, 0.55) + 0.08, 1.0)
	if absf(petal_color.h - center_color.h) < 0.08:
		center_color.h = fposmod(petal_color.h + 0.5, 1.0)
		center_color.s = minf(center_color.s + 0.2, 1.0)
		center_color.v = minf(center_color.v + 0.1, 1.0)
	var center := MeshInstance3D.new()
	center.mesh = VoxelMat.get_box(Vector3(
		VOXEL_SIZE * FLOWER_CENTER, VOXEL_SIZE * FLOWER_CENTER, VOXEL_SIZE * FLOWER_CENTER))
	center.material_override = VoxelMat.make_flower_foliage(center_color)
	center.position = Vector3(0, VOXEL_SIZE * 0.045, 0)
	nodes.append(center)
	for side in [-1.0, 1.0]:
		var stamen := MeshInstance3D.new()
		stamen.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.05, VOXEL_SIZE * 0.09, VOXEL_SIZE * 0.05))
		stamen.material_override = VoxelMat.make_flower_foliage(center_color.lightened(0.15))
		stamen.position = Vector3(side * VOXEL_SIZE * 0.05, VOXEL_SIZE * 0.085, 0)
		nodes.append(stamen)
	# Petals fan tightly so the bloom stays a detail ON the tip rather than a
	# separate object floating near it. See FLOWER_PETAL_SPREAD.
	for i in n_petals:
		var angle: float = float(i) / float(n_petals) * TAU
		var spread: float = open_frac * VOXEL_SIZE * FLOWER_PETAL_SPREAD
		var petal := MeshInstance3D.new()
		petal.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * FLOWER_PETAL_W, VOXEL_SIZE * FLOWER_PETAL_H,
			VOXEL_SIZE * FLOWER_PETAL_D))
		var shade: float = sin(float(i) * 2.3) * 0.08
		var pc: Color = Color(
			clampf(petal_color.r + shade, 0.0, 1.0),
			clampf(petal_color.g + shade, 0.0, 1.0),
			clampf(petal_color.b + shade, 0.0, 1.0),
		)
		petal.material_override = VoxelMat.make_flower_foliage(pc)
		petal.position = Vector3(
			cos(angle) * spread,
			-VOXEL_SIZE * 0.01 - open_frac * VOXEL_SIZE * 0.02,
			sin(angle) * spread,
		)
		petal.rotation.z = cos(angle) * open_frac * FLOWER_PETAL_TILT
		petal.rotation.x = sin(angle) * open_frac * FLOWER_PETAL_TILT
		nodes.append(petal)
	return nodes


static func update_flower(nodes: Array, n_petals: int, open_frac: float) -> void:
	n_petals = clampi(n_petals, 4, 6)
	if nodes.size() < n_petals + 1:
		return
	# nodes[0]=center, [1..2]=stamen, [3..3+n_petals-1]=outer petals
	var petal_start: int = 3
	for i in n_petals:
		var angle: float = float(i) / float(n_petals) * TAU
		var spread: float = open_frac * VOXEL_SIZE * FLOWER_PETAL_SPREAD
		var idx: int = petal_start + i
		if idx >= nodes.size():
			break
		var petal: Node3D = nodes[idx]
		if is_instance_valid(petal):
			petal.position = Vector3(
				cos(angle) * spread,
				-VOXEL_SIZE * 0.01 - open_frac * VOXEL_SIZE * 0.02,
				sin(angle) * spread,
			)
			petal.rotation.z = cos(angle) * open_frac * FLOWER_PETAL_TILT
			petal.rotation.x = sin(angle) * open_frac * FLOWER_PETAL_TILT


# ---- Seed pod ----
# Darkened, slightly larger than a bud. Precursor to seed release.
static func build_seed_pod(color: Color, split: float = 0.35) -> Array:
	var nodes: Array = []
	var ripe: float = clampf(split, 0.0, 1.0)
	var pod: Color = Color(0.34, 0.55, 0.28).lerp(Color(0.42, 0.28, 0.14), ripe)
	pod = pod.lerp(color, 0.25)
	for side in [-1.0, 1.0]:
		var lobe := MeshInstance3D.new()
		lobe.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * 0.27, VOXEL_SIZE * 0.48, VOXEL_SIZE * 0.32))
		lobe.material_override = VoxelMat.make_flower_foliage(pod)
		lobe.position = Vector3(side * VOXEL_SIZE * (0.08 + ripe * 0.12), VOXEL_SIZE * 0.05, 0)
		lobe.rotation.z = side * ripe * 0.35
		nodes.append(lobe)
	return nodes


# Cattail / emergent stem — brown cigar spike above the meniscus.
static func build_spike_bud(color: Color) -> Array:
	var nodes: Array = []
	for i in 3:
		var seg := MeshInstance3D.new()
		seg.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.32, VOXEL_SIZE * 0.45, VOXEL_SIZE * 0.32))
		seg.material_override = VoxelMat.make_flower_foliage(color.darkened(0.15 + float(i) * 0.05))
		seg.position = Vector3(0, float(i) * VOXEL_SIZE * 0.36 - VOXEL_SIZE * 0.08, 0)
		nodes.append(seg)
	return nodes


static func build_spike_flower(stalk_color: Color, tip_color: Color) -> Array:
	var nodes: Array = build_spike_bud(stalk_color.darkened(0.1))
	for i in 5:
		var along: float = float(i) / 4.0
		var floret := MeshInstance3D.new()
		var open: float = 1.0 - along
		var ang: float = float(i) * 2.39996  # golden-angle raceme florets
		floret.mesh = VoxelMat.get_box(Vector3(
			VOXEL_SIZE * lerpf(0.14, 0.24, open),
			VOXEL_SIZE * 0.14,
			VOXEL_SIZE * lerpf(0.14, 0.24, open)))
		floret.material_override = VoxelMat.make_flower_foliage(
			tip_color if open > 0.35 else stalk_color.darkened(0.1))
		floret.position = Vector3(
			cos(ang) * VOXEL_SIZE * 0.10 * (0.4 + 0.6 * open),
			VOXEL_SIZE * (0.12 + along * 0.85),
			sin(ang) * VOXEL_SIZE * 0.10 * (0.4 + 0.6 * open))
		floret.rotation.y = ang
		nodes.append(floret)
	return nodes


# Crypt / column — vertical spathe that continues the stem, not a lone cube.
static func build_crypt_bud(color: Color) -> Array:
	var nodes: Array = []
	for spec in [
		[Vector3(0.0, VOXEL_SIZE * 0.10, 0.0), Vector3(0.36, 0.36, 0.32)],
		[Vector3(0.0, VOXEL_SIZE * 0.28, VOXEL_SIZE * 0.04), Vector3(0.24, 0.24, 0.20)],
		[Vector3(0.0, VOXEL_SIZE * 0.18, -VOXEL_SIZE * 0.06), Vector3(0.20, 0.20, 0.16)],
	]:
		var spathe := MeshInstance3D.new()
		spathe.mesh = VoxelMat.get_box(VOXEL_SIZE * spec[1])
		spathe.material_override = VoxelMat.make_flower_foliage(color.darkened(0.12))
		spathe.position = spec[0]
		nodes.append(spathe)
	return nodes


static func build_crypt_flower(petal_color: Color, center_color: Color) -> Array:
	var nodes: Array = []
	var cream: bool = petal_color.v > 0.78 and petal_color.s < 0.22
	if not cream:
		petal_color = petal_color.lerp(Color8(140, 36, 52), 0.62)
		center_color = center_color.lerp(Color8(245, 228, 196), 0.7)
	# Curved aroid spathe bract cupping the upright spadix.
	var hood := MeshInstance3D.new()
	hood.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.36, VOXEL_SIZE * 0.34, VOXEL_SIZE * 0.13))
	hood.material_override = VoxelMat.make_flower_foliage(petal_color)
	hood.position = Vector3(0.0, VOXEL_SIZE * 0.18, -VOXEL_SIZE * 0.07)
	hood.rotation = Vector3(-0.28, 0.35, 0.12)
	nodes.append(hood)
	var spadix := MeshInstance3D.new()
	spadix.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.13, VOXEL_SIZE * 0.30, VOXEL_SIZE * 0.13))
	spadix.material_override = VoxelMat.make_flower_foliage(center_color)
	spadix.position = Vector3(0.0, VOXEL_SIZE * 0.22, VOXEL_SIZE * 0.03)
	nodes.append(spadix)
	# Lower wrapping bract base.
	var spathe := MeshInstance3D.new()
	spathe.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.26, VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.18))
	spathe.material_override = VoxelMat.make_flower_foliage(petal_color.darkened(0.10))
	spathe.position = Vector3(0.0, VOXEL_SIZE * 0.06, -VOXEL_SIZE * 0.02)
	nodes.append(spathe)
	return nodes


# ---- Color helpers ----

# Compute leaf voxel color based on position along the leaf (t: 0=base, 1=tip),
# age fraction (0=new, 1=old), and whether this is the midrib.
static func _leaf_color(ramp: Array, t: float, age_frac: float,
		is_midrib: bool) -> Color:
	if ramp.size() < 2:
		return Color8(60, 130, 70)
	# Newer growth is brighter (higher ramp index); older is darker.
	var ramp_t: float = clampf(t * 0.6 + (1.0 - age_frac) * 0.4, 0.0, 1.0)
	var idx_f: float = ramp_t * float(ramp.size() - 1)
	var idx_lo: int = clampi(int(idx_f), 0, ramp.size() - 2)
	var idx_hi: int = idx_lo + 1
	var frac: float = idx_f - float(idx_lo)
	var color: Color = (ramp[idx_lo] as Color).lerp(ramp[idx_hi] as Color, frac)
	# Midrib catches light for visible venation.
	if is_midrib:
		color = color.lightened(0.16)
	# Fresh tip growth reads one step brighter than the blade interior.
	if t > 0.82 and not is_midrib:
		color = color.lightened((t - 0.82) * 0.55)
	# Old leaves darken overall.
	if age_frac > 0.7:
		color = color.darkened((age_frac - 0.7) * 0.3)
	# Bronze new-growth tint — Anubias coffeefolia / Crypt brown wendtii
	# read as bronze-purple when leaves first emerge, then green up over
	# their first ~minute. We apply a small lerp toward a bronze target
	# when age_frac is very young (< 0.15).
	if age_frac < 0.15:
		var youth: float = 1.0 - age_frac / 0.15
		var bronze: Color = Color(0.62, 0.40, 0.25)
		color = color.lerp(bronze, youth * 0.22)
	return color


# Apply Bucephalandra-style iridescent sheen — a view-angle independent
# soft purple-blue overlay on the brightest voxels. Done CPU-side at
# build time as a color shift; per-instance shader variants would need
# the multimesh path to carry an extra custom data slot which is overkill
# for the visual we want. Called from _modify_color path when the genome
# carries `iridescence > 0`.
static func iridescent_shift(base: Color, t: float, strength: float) -> Color:
	if strength <= 0.0:
		return base
	# Stronger near the tip (brightest part of the leaf), zero near base.
	var k: float = smoothstep(0.4, 1.0, t) * strength
	# Iridescent target — cool purple/teal with extra value boost.
	var iri: Color = Color(0.45, 0.42, 0.72)
	return base.lerp(iri, k * 0.35)


# Compute a stress/deficiency color by lerping toward a stress palette.
static func stress_color(base_color: Color, stress_level: float,
		stress_ramp: Array) -> Color:
	if stress_ramp.is_empty() or stress_level <= 0.0:
		return base_color
	var idx: int = clampi(int(stress_level * float(stress_ramp.size())),
		0, stress_ramp.size() - 1)
	return base_color.lerp(stress_ramp[idx] as Color, clampf(stress_level, 0.0, 0.8))
