# Voxel material factory.
#
# Caches the compiled voxel.gdshader once and produces a fresh ShaderMaterial
# per call with the requested albedo. The shader is unshaded + face-based, so
# each cube reads as a 3D object without needing a directional light.

extends RefCounted
class_name VoxelMat

const SHADER_PATH := "res://shaders/voxel.gdshader"
const _ShaderWarmCapture = preload("res://scripts/shader_warm_capture.gd")
const _BakedCaustics = preload("res://scripts/baked_caustics.gd")
const _RoomBuilder = preload("res://scripts/world_room_builder.gd")
static var _shader: Shader = null


static func _get_shader() -> Shader:
	if _shader == null:
		_shader = load(SHADER_PATH) as Shader
	return _shader


static var _mat_cache: Dictionary = {}
static var _fauna_mat_cache: Dictionary = {}
static var _mesh_cache: Dictionary = {}

# Color quantization for cache keys. Bumped 0.01 → 0.04 — 256 levels per
# channel was ~16M unique colors, way more than the palette quantize
# shader could distinguish anyway. 25 levels (0.04) per channel = 15,625
# unique colors total, still way past the visible palette. Result: 10×
# smaller caches without any visual difference.
const _CACHE_SNAP: float = 0.04
# Bound the foliage + fauna caches so a long play session with mutated
# plant colors doesn't grow the cache to thousands of materials. When
# we cross the limit we drop the oldest entries via a queue of keys.
const _CACHE_MAX: int = 800
static var _foliage_key_queue: Array = []
static var _fauna_key_queue: Array = []


# Snap a color to the cache's quantization grid. Used as the dict key.
static func _snap(c: Color) -> Color:
	return Color(
		snappedf(c.r, _CACHE_SNAP),
		snappedf(c.g, _CACHE_SNAP),
		snappedf(c.b, _CACHE_SNAP))


# Evict the oldest entries from a cache when it exceeds _CACHE_MAX.
# Pops half the over-quota so we don't churn one-pop-per-add. Materials
# go to garbage collection naturally — they're RefCounted.
static func _cache_admit(cache: Dictionary, queue: Array, key, value) -> void:
	if cache.size() >= _CACHE_MAX:
		var drop_count: int = int(_CACHE_MAX / 4.0)
		for i in range(drop_count):
			if queue.is_empty():
				break
			var old_key = queue.pop_front()
			cache.erase(old_key)
	cache[key] = value
	queue.append(key)


static func _cache_put_bounded(cache: Dictionary, key: Variant, value: Variant, limit: int = _CACHE_MAX) -> void:
	if cache.size() >= limit:
		var drop_n: int = maxi(1, limit >> 2)
		var keys: Array = cache.keys()
		for i in mini(drop_n, keys.size()):
			cache.erase(keys[i])
	cache[key] = value


static func shutdown() -> void:
	_shader = null
	_mat_cache.clear()
	_fauna_mat_cache.clear()
	_mesh_cache.clear()
	_foliage_key_queue.clear()
	_fauna_key_queue.clear()
	_room_mat_cache.clear()
	_fauna_mm_template = null
	_fauna_skinned_template = null
	_fauna_mm_mats.clear()
	_sub_opaque_shader = null
	_sub_opaque_mat_cache.clear()
	_sub_caustic_shader = null
	_sub_caustic_mat_cache.clear()
	_foliage_shader = null
	_foliage_mat_cache.clear()
	_flower_foliage_cache.clear()
	_water_shader = null
	_bubble_shader = null
	_bubble_mat = null
	_ripple_shader = null
	_ripple_mat = null
	_glass_shader = null
	_glass_mat = null
	_silicone_shader = null
	_silicone_mat = null
	_trans_shader = null
	_trans_cache.clear()
	_mouthbrood_cache.clear()
	_foliage_mm_mats.clear()
	_voxel_mm_mat = null
	_occluder_img = null
	_occluder_tex = null
	_blob_shadow_img = null
	_blob_shadow_tex = null
	_palette_cfg_pending = null
	_palette_water_pending = null
	_palette_pending = false
	_palette_hash = 0
	_shader_warm_done = false

const FAUNA_SATURATION: float = 1.30
const FAUNA_SSS_DEFAULT: float = 0.22
const FAUNA_IRID_DEFAULT: float = 0.18
const FAUNA_SSS_EXPERIMENTAL: float = 0.34
const FAUNA_IRID_EXPERIMENTAL: float = 0.45
const FAUNA_RIM: float = 0.58
# Originally 1.12. Bumping past ~1.15 makes the palette-quantize dither
# pattern read as a visible grid on bright fish — neighbouring palette
# entries land too far apart in value. 1.14 keeps fauna slightly above
# plants without tripping the dither moiré.
const FAUNA_VALUE: float = 1.14
const FAUNA_LIGHTEN: float = 0.05    # restored from 0.07 — same dither reason
# Plants get a separate, more aggressive saturation push so the greens
# read as planted-tank-green rather than muted forest-green. Reds + tans
# (stems, leaf undersides, bronze new growth) keep the base boost so they
# don't oversaturate into neon.
const FOLIAGE_GREEN_SATURATION: float = 1.55  # hue in green band
const FOLIAGE_OTHER_SATURATION: float = 1.30  # all other hues
const FOLIAGE_VALUE: float = 1.08             # subtler than fauna so plants
											  # don't outshine creatures


static func boost_life_color(color: Color, sat_mult: float = FAUNA_SATURATION) -> Color:
	if color.a < 0.04:
		return color
	var h: float = color.h
	var s: float = clampf(color.s * sat_mult, 0.0, 1.0)
	var v: float = clampf(color.v * FAUNA_VALUE + FAUNA_LIGHTEN, 0.0, 1.0)
	return Color.from_hsv(h, s, v, color.a)


static func _biotope_fauna_sat_mult() -> float:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tc: Node = AppServices.tank_config()
		if tc != null:
			var Aesthetics := preload("res://scripts/aesthetics_runtime.gd")
			var key: String = Aesthetics.biotope_palette_key(tc)
			return Aesthetics.fauna_saturation_mult(key)
	return FAUNA_SATURATION


# Plant-specific color boost. Pushes greens to "vibrant aquarium green"
# saturation while keeping other hues (red/copper/bronze leaf accents)
# at the default boost. Reads naturally on the existing palette ramps
# without breaking red plants like Ludwigia / Rotala macrandra.
# Green band in Godot's HSV is roughly hue 0.22..0.42 (≈80°..150°).
static func boost_foliage_color(color: Color) -> Color:
	if color.a < 0.04:
		return color
	var h: float = color.h
	var sat_mult: float
	if h >= 0.22 and h <= 0.42:
		sat_mult = FOLIAGE_GREEN_SATURATION
	else:
		sat_mult = FOLIAGE_OTHER_SATURATION
	var s: float = clampf(color.s * sat_mult, 0.0, 1.0)
	var v: float = clampf(color.v * FOLIAGE_VALUE, 0.0, 1.0)
	return Color.from_hsv(h, s, v, color.a)


static func get_box(size: Vector3) -> BoxMesh:
	var key: Vector3 = Vector3(snappedf(size.x, 0.01), snappedf(size.y, 0.01), snappedf(size.z, 0.01))
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var bm := BoxMesh.new()
	bm.size = size
	_cache_put_bounded(_mesh_cache, key, bm)
	return bm


static var _room_mat_cache: Dictionary = {}

# Room-side materials. Same voxel.gdshader as `make()` but with the
# room_haze_strength uniform pre-set so the desk + wall + props fade
# toward a warm haze with view distance. Tank-side voxels keep using
# `make()` and stay crisp.
static func make_room(color: Color, haze_strength: float = 0.65,
		haze_color: Color = Color(0.20, 0.18, 0.17)) -> ShaderMaterial:
	var key: String = "%s_%s" % [
		Color(snappedf(color.r, 0.01), snappedf(color.g, 0.01), snappedf(color.b, 0.01)),
		snappedf(haze_strength, 0.05)]
	if _room_mat_cache.has(key):
		return _room_mat_cache[key]
	var m := ShaderMaterial.new()
	m.shader = _get_shader()
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("room_haze_strength", haze_strength)
	var capped_haze: Color = _RoomBuilder.clamp_luma(haze_color,
		_RoomBuilder.ROOM_HAZE_LUMA_CEILING)
	m.set_shader_parameter("room_haze_color",
		Vector3(capped_haze.r, capped_haze.g, capped_haze.b))
	# Gentler palette tint + lower value so room never out-competes the tank.
	m.set_shader_parameter("palette_global_scale", 0.35)
	m.set_shader_parameter("palette_saturation", 0.72)
	m.set_shader_parameter("palette_value", 0.82)
	# REAL_TANK_FIDELITY #183 — subtle orange-peel / plaster grain on walls.
	#
	# Dropped 0.55 -> 0.18 with the palette lock (VISUAL_DIRECTIONS #5/#7).
	# The grain multiplies the surface by up to +/-24% brightness. Before the
	# lock, the post chain smeared that across off-palette intermediates and it
	# read as texture; with every output pixel snapped to a palette entry, a
	# 24% wobble is a whole rung, and a flat plaster wall came out as
	# salt-and-pepper across two browns. Sub-rung grain is grain; supra-rung
	# grain is noise.
	# HOLISTIC #072 — quieter room grain so the aquarium keeps first glance.
	m.set_shader_parameter("grain_variation", 0.11)
	_cache_put_bounded(_room_mat_cache, key, m)
	return m


# Push a shared haze tint onto all cached room materials (desk/wall props).
# VISUAL_DIRECTIONS #2 — the room's aerial-perspective target, clamped here
# rather than at each call site. This is the uniform that took a wall authored
# at luma 87 and rendered it at 143, level with the mid-water it is supposed
# to sit behind. The ceiling is enforced at the write so no caller — including
# the night path, which lerps the haze toward the fixture colour — can raise
# the background back through the subject.
static func update_room_haze(color: Color) -> void:
	var capped: Color = _RoomBuilder.clamp_luma(color, _RoomBuilder.ROOM_HAZE_LUMA_CEILING)
	var hc := Vector3(capped.r, capped.g, capped.b)
	for m in _room_mat_cache.values():
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("room_haze_color", hc)


static func make(color: Color) -> ShaderMaterial:
	# Snap + cache; _mat_cache isn't queue-tracked because the base mat
	# stays under ~200 entries naturally (substrate + hardscape voxel set).
	var cache_key: Color = _snap(color)
	if _mat_cache.has(cache_key):
		return _mat_cache[cache_key]

	var m := ShaderMaterial.new()
	m.shader = _get_shader()
	m.set_shader_parameter("albedo", color)
	_cache_put_bounded(_mat_cache, cache_key, m)
	return m


static func _experimental_on() -> bool:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var tc: Node = AppServices.tank_config()
		if tc != null:
			return bool(tc.get("experimental_visuals"))
	return false


static func make_fauna(color: Color) -> ShaderMaterial:
	var boosted: Color = boost_life_color(color, _biotope_fauna_sat_mult())
	var cache_key: Color = _snap(boosted)
	if _fauna_mat_cache.has(cache_key):
		var cached: ShaderMaterial = _fauna_mat_cache[cache_key]
		cached.set_shader_parameter("fauna_rim", FAUNA_RIM)
		return cached
	var m: ShaderMaterial = make(boosted).duplicate()
	m.set_shader_parameter("palette_category", 1)
	m.set_shader_parameter("color_vibrancy", 1.24)
	var exp_on: bool = _experimental_on()
	m.set_shader_parameter("sss_strength",
		FAUNA_SSS_EXPERIMENTAL if exp_on else FAUNA_SSS_DEFAULT)
	m.set_shader_parameter("irid_strength",
		FAUNA_IRID_EXPERIMENTAL if exp_on else FAUNA_IRID_DEFAULT)
	m.set_shader_parameter("sss_color", Vector3(1.0, 0.85, 0.62))
	m.set_shader_parameter("fauna_rim", FAUNA_RIM)
	_cache_admit(_fauna_mat_cache, _fauna_key_queue, cache_key, m)
	return m


# Lightweight color carrier for FaunaVoxelBuilder — no shader, no cache entry.
static func fauna_color_carrier(color: Color) -> ShaderMaterial:
	var boosted: Color = boost_life_color(color, _biotope_fauna_sat_mult())
	var m := ShaderMaterial.new()
	m.set_shader_parameter("albedo", boosted)
	return m


static func fauna_color_from_material(mat: Material) -> Color:
	if mat is ShaderMaterial:
		return read_albedo(mat as ShaderMaterial)
	return Color.WHITE


static var _fauna_mm_template: ShaderMaterial = null
static var _fauna_skinned_template: ShaderMaterial = null
static var _fauna_mm_mats: Array[WeakRef] = []
const FAUNA_MM_SHADER_PATH := "res://shaders/voxel_fauna_mm.gdshader"
const FAUNA_SKINNED_SHADER_PATH := "res://shaders/voxel_fauna_skinned.gdshader"


# Both fauna MultiMesh shaders share fauna_mm_common.gdshaderinc, so they take
# the same defaults and the same registry-driven uniform pushes.
static func _apply_fauna_mm_defaults(m: ShaderMaterial) -> void:
	m.set_shader_parameter("color_vibrancy", 1.24)
	var exp_on: bool = _experimental_on()
	m.set_shader_parameter("sss_strength",
		FAUNA_SSS_EXPERIMENTAL if exp_on else FAUNA_SSS_DEFAULT)
	m.set_shader_parameter("irid_strength",
		FAUNA_IRID_EXPERIMENTAL if exp_on else FAUNA_IRID_DEFAULT)
	m.set_shader_parameter("sss_color", Vector3(1.0, 0.85, 0.62))
	m.set_shader_parameter("fauna_rim", FAUNA_RIM)


static func _ensure_fauna_mm_template() -> void:
	if _fauna_mm_template != null and is_instance_valid(_fauna_mm_template):
		return
	_fauna_mm_template = ShaderMaterial.new()
	_fauna_mm_template.shader = load(FAUNA_MM_SHADER_PATH) as Shader
	_apply_fauna_mm_defaults(_fauna_mm_template)


static func _ensure_fauna_skinned_template() -> void:
	if _fauna_skinned_template != null and is_instance_valid(_fauna_skinned_template):
		return
	_fauna_skinned_template = ShaderMaterial.new()
	_fauna_skinned_template.shader = load(FAUNA_SKINNED_SHADER_PATH) as Shader
	_apply_fauna_mm_defaults(_fauna_skinned_template)


static func make_fauna_mm() -> ShaderMaterial:
	_ensure_fauna_mm_template()
	var m: ShaderMaterial = _fauna_mm_template.duplicate() as ShaderMaterial
	# The registry observes live materials; it must not own dead animal bodies.
	if _fauna_mm_mats.size() % 64 == 0:
		_live_fauna_mm_mats()
	_fauna_mm_mats.append(weakref(m))
	return m


# Species-batch variant with the GPU bone palette (fauna_species_batch.gd owns
# the texture). Joins the same registry so aquatic/fixture/rim uniform pushes
# reach it — the shaders share every uniform name.
static func make_fauna_skinned() -> ShaderMaterial:
	_ensure_fauna_skinned_template()
	var m: ShaderMaterial = _fauna_skinned_template.duplicate() as ShaderMaterial
	if _fauna_mm_mats.size() % 64 == 0:
		_live_fauna_mm_mats()
	_fauna_mm_mats.append(weakref(m))
	return m


static func _live_fauna_mm_mats() -> Array[ShaderMaterial]:
	var live: Array[ShaderMaterial] = []
	var kept: Array[WeakRef] = []
	for ref in _fauna_mm_mats:
		var value: Variant = ref.get_ref()
		if is_instance_valid(value) and value is ShaderMaterial:
			live.append(value as ShaderMaterial)
			kept.append(ref)
	_fauna_mm_mats = kept
	return live


static func refresh_fauna_rims() -> void:
	for m in _fauna_mat_cache.values():
		if m is ShaderMaterial and (m as ShaderMaterial).get_shader_parameter("fauna_rim") != null:
			(m as ShaderMaterial).set_shader_parameter("fauna_rim", FAUNA_RIM)
	for m in _live_fauna_mm_mats():
		if is_instance_valid(m) and m is ShaderMaterial \
				and (m as ShaderMaterial).get_shader_parameter("fauna_rim") != null:
			(m as ShaderMaterial).set_shader_parameter("fauna_rim", FAUNA_RIM)


static func make_metallic_fauna(color: Color, strength: float = 0.55) -> ShaderMaterial:
	var m: ShaderMaterial = make_fauna(color)
	m.set_shader_parameter("metallic_strength", clampf(strength, 0.0, 1.0))
	var irid: float = float(m.get_shader_parameter("irid_strength"))
	m.set_shader_parameter("irid_strength", maxf(irid, 0.22))
	return m


static var _sub_opaque_shader: Shader = null
const SUB_OPAQUE_SHADER_PATH := "res://shaders/substrate_opaque.gdshader"

static func _get_sub_opaque_shader() -> Shader:
	if _sub_opaque_shader == null:
		_sub_opaque_shader = load(SUB_OPAQUE_SHADER_PATH) as Shader
	return _sub_opaque_shader

static var _sub_opaque_mat_cache: Dictionary = {}

# VISUAL_TRUTH #168 — matte dark soils vs blooming bright sands under direct beam.
const _SUBSTRATE_BEAM_RESPONSE: Dictionary = {
	1: 1.08,
	2: 0.70,
	3: 1.45,
	4: 0.76,
	5: 0.82,
	7: 1.52,
	8: 0.74,
	10: 1.38,
}


static func substrate_beam_response(material_id: int) -> float:
	return float(_SUBSTRATE_BEAM_RESPONSE.get(material_id, 1.0))


static func make_substrate_opaque(color: Color, material_id: int = 0) -> ShaderMaterial:
	var cache_key: String = "%d_%s" % [material_id, str(snappedf(color.r, 0.02))]
	if _sub_opaque_mat_cache.has(cache_key):
		return _sub_opaque_mat_cache[cache_key]
	var m := ShaderMaterial.new()
	m.shader = _get_sub_opaque_shader()
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("material_id", material_id)
	var is_bright_sand: bool = (material_id == 3
		and (color.r * 0.299 + color.g * 0.587 + color.b * 0.114) > 0.58)
	m.set_shader_parameter("palette_saturation", 1.0 if is_bright_sand else 0.82)
	m.set_shader_parameter("beam_response", substrate_beam_response(material_id))
	_cache_put_bounded(_sub_opaque_mat_cache, cache_key, m)
	return m


static var _sub_caustic_shader: Shader = null
const SUB_CAUSTIC_SHADER_PATH := "res://shaders/substrate_caustic.gdshader"

static func _get_sub_caustic_shader() -> Shader:
	if _sub_caustic_shader == null:
		_sub_caustic_shader = load(SUB_CAUSTIC_SHADER_PATH) as Shader
	return _sub_caustic_shader

static var _sub_caustic_mat_cache: Dictionary = {}
static var _shader_perf_tier: int = 0


static func shader_perf_tier() -> int:
	return _shader_perf_tier


static func set_shader_perf_tier(tier: int) -> void:
	_shader_perf_tier = clampi(tier, 0, 2)
	_ShaderWarmCapture.record("shader_perf_tier_%d" % _shader_perf_tier)
	var blob_max: int = 16 if _shader_perf_tier >= 2 else 32
	var caustic_on: float = 0.0 if _shader_perf_tier >= 2 else 1.0
	var irid: float = 0.35 if _shader_perf_tier >= 1 else 1.0
	var outline_scale: float = 0.0 if _shader_perf_tier >= 2 else 1.0
	var region_dither: float = 0.0 if _shader_perf_tier >= 2 else 1.0
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("blob_shadow_max", blob_max)
			mat.set_shader_parameter("caustic_enabled", caustic_on)
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("iridescence_mix", irid)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("sss_strength", 0.45 if _shader_perf_tier >= 2 else 0.85)
			mat.set_shader_parameter("aquatic_caustic_intensity", 0.0 if _shader_perf_tier >= 2 else 1.0)
			mat.set_shader_parameter("wet_sheen_strength", 0.10 if _shader_perf_tier >= 2 else 0.32)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("aquatic_caustic_intensity", 0.0 if _shader_perf_tier >= 2 else 1.0)
		mat.set_shader_parameter("wet_sheen_strength", 0.10 if _shader_perf_tier >= 2 else 0.32)
	_shader_tier_post_outline = outline_scale
	_shader_tier_post_dither = region_dither


static var _shader_tier_post_outline: float = 1.0
static var _shader_tier_post_dither: float = 1.0


static func tier_post_outline_scale() -> float:
	return _shader_tier_post_outline


static func tier_post_region_dither() -> float:
	return _shader_tier_post_dither

static func make_substrate_caustic(color: Color, material_id: int = 0,
		patina_kind: int = 0, patina: float = 0.0, floor_y: float = 1.6) -> ShaderMaterial:
	var cache_key: String = "%d_%s" % [material_id, str(snappedf(color.r, 0.02))]
	if patina_kind > 0:
		cache_key = "hs%d_%d_%s_%s_%s" % [patina_kind, material_id, str(color),
			str(snappedf(patina, 0.05)), str(snappedf(floor_y, 0.05))]
	if _sub_caustic_mat_cache.has(cache_key):
		return _sub_caustic_mat_cache[cache_key]
	var m := ShaderMaterial.new()
	m.shader = _get_sub_caustic_shader()
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("material_id", material_id)
	if patina_kind > 0:
		m.set_shader_parameter("patina", patina)
		m.set_shader_parameter("patina_kind", patina_kind)
		m.set_shader_parameter("patina_floor_y", floor_y)
	m.set_shader_parameter("palette_saturation", 0.82)
	m.set_shader_parameter("blob_shadow_max", 16 if _shader_perf_tier >= 2 else 32)
	# Baked two-layer caustic tile on every tier (see baked_caustics.gd).
	_BakedCaustics.apply_to_material(m, _shader_perf_tier)
	_cache_put_bounded(_sub_caustic_mat_cache, cache_key, m)
	return m

# Hardscape that has been underwater a while (REAL_TANK top-10 #7): the
# substrate shader with its patina pass on. kind 1 = wood, 2 = stone.
const HARDSCAPE_PATINA: float = 1.0


static func make_hardscape(color: Color, kind: int, floor_y: float) -> ShaderMaterial:
	return make_substrate_caustic(color, 0, kind, HARDSCAPE_PATINA, floor_y)


static var _foliage_shader: Shader = null
const FOLIAGE_SHADER_PATH := "res://shaders/foliage.gdshader"

static func _get_foliage_shader() -> Shader:
	if _foliage_shader == null:
		_foliage_shader = load(FOLIAGE_SHADER_PATH) as Shader
	return _foliage_shader

static var _foliage_mat_cache: Dictionary = {}

static func make_foliage(color: Color) -> ShaderMaterial:
	# Plants use the green-aware boost so canopy reads as vibrant aquarium
	# green while still letting red plants (Ludwigia, Rotala, AR) keep
	# their saturated reds.
	var boosted: Color = boost_foliage_color(color)
	var cache_key: Color = _snap(boosted)
	if _foliage_mat_cache.has(cache_key):
		return _foliage_mat_cache[cache_key]

	var m := ShaderMaterial.new()
	m.shader = _get_foliage_shader()
	m.set_shader_parameter("albedo", boosted)
	# 1.22 — was 1.28. Plants kept the green-aware boost in
	# boost_foliage_color so they still read vibrant, but lowering the
	# shader vibrancy a notch reduces palette banding on dense leaves.
	m.set_shader_parameter("color_vibrancy", 1.22)
	m.set_shader_parameter("sss_color", Vector3(0.85, 1.0, 0.55))
	_cache_admit(_foliage_mat_cache, _foliage_key_queue, cache_key, m)
	return m


# Surface blooms — rigid tip ornaments. Any GPU sway detaches petals from the
# stem tip and reads as floating candy boxes bouncing in the water column.
static var _flower_foliage_cache: Dictionary = {}


static func make_flower_foliage(color: Color) -> ShaderMaterial:
	var key: String = "%s" % [str(_snap(color))]
	if _flower_foliage_cache.has(key):
		return _flower_foliage_cache[key]
	# Fresh material — do not duplicate a live foliage cache entry that later
	# receives flow/gust writes. Blooms stay visually in the plant family but
	# their vertices never leave the authored mesh.
	var boosted: Color = boost_foliage_color(color)
	var m := ShaderMaterial.new()
	m.shader = _get_foliage_shader()
	m.set_shader_parameter("albedo", boosted)
	m.set_shader_parameter("color_vibrancy", 1.42)
	m.set_shader_parameter("sss_color", Vector3(0.85, 1.0, 0.55))
	m.set_shader_parameter("sway_amplitude", 0.0)
	m.set_shader_parameter("sway_speed", 0.0)
	m.set_shader_parameter("flutter_amplitude", 0.0)
	m.set_shader_parameter("flutter_speed", 0.0)
	m.set_shader_parameter("flow_strength", 0.0)
	m.set_shader_parameter("motion_lock", 1.0)
	_cache_put_bounded(_flower_foliage_cache, key, m)
	return m


static func update_caustic_uniforms(intensity: float, color: Color, speed_scale: float = 1.0, surface_y: float = -1.0, phase: float = 0.0) -> void:
	var scale: float = 1.0 if _shader_perf_tier < 2 else 0.55
	var eff: float = intensity * scale
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("caustic_intensity", eff)
			mat.set_shader_parameter("light_color", color)
			mat.set_shader_parameter("caustic_speed", 0.8 * speed_scale)
			mat.set_shader_parameter("caustic_phase", phase)
			if surface_y > 0.0:
				mat.set_shader_parameter("water_surface_y", surface_y)


static func update_substrate_wave_scale(wave_scale: float) -> void:
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("wave_scale", wave_scale)


static func update_substrate_wave_speed(wave_speed: float) -> void:
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("wave_speed", wave_speed)


static func update_floater_holes(holes: PackedVector4Array, count: int) -> void:
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("floater_holes", holes)
			mat.set_shader_parameter("floater_hole_count", count)


static var _water_shader: Shader = null
const WATER_SHADER_PATH := "res://shaders/water.gdshader"

static func _get_water_shader() -> Shader:
	if _water_shader == null:
		_water_shader = load(WATER_SHADER_PATH) as Shader
	return _water_shader


static func make_water(shallow: Color, deep: Color, floor_y: float, surface_y: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_water_shader()
	m.set_shader_parameter("shallow_color", shallow)
	m.set_shader_parameter("deep_color", deep)
	m.set_shader_parameter("water_floor_y", floor_y)
	m.set_shader_parameter("water_surface_y", surface_y)
	_BakedCaustics.apply_to_material(m, _shader_perf_tier)
	return m


static var _bubble_shader: Shader = null
const BUBBLE_SHADER_PATH := "res://shaders/bubble.gdshader"
static var _bubble_mat: ShaderMaterial = null

static func _get_bubble_shader() -> Shader:
	if _bubble_shader == null:
		_bubble_shader = load(BUBBLE_SHADER_PATH) as Shader
	return _bubble_shader


static func make_bubble(color: Color = Color(0.78, 0.92, 0.96, 0.42),
		emissive_boost: float = 1.0) -> ShaderMaterial:
	if emissive_boost <= 1.001 and _bubble_mat != null:
		return _bubble_mat
	var m := ShaderMaterial.new()
	m.shader = _get_bubble_shader()
	m.set_shader_parameter("bubble_color", color)
	m.set_shader_parameter("emissive_boost", emissive_boost)
	if emissive_boost <= 1.001:
		_bubble_mat = m
	return m


# Overbright albedo for fixture LEDs / emissive voxels — punches through
# the palette-quantize night burnthrough path without a separate shader.
static func make_emissive(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _get_shader()
	var luma: float = color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	var albedo: Color = color
	if luma > 0.2 and luma < 0.92:
		albedo = Color(color.r, color.g, color.b, color.a) * (0.92 / luma)
	m.set_shader_parameter("albedo", albedo)
	# Keep fixture panels hot through palette tint + night quantize.
	m.set_shader_parameter("palette_value", 1.18)
	# A lamp is not lit by its own cone (VISUAL_DIRECTIONS #1). Without this
	# the fixture cone dims the emissive panel — the brightest object in the
	# frame — because the panel sits above the tank, outside the cone it casts.
	m.set_shader_parameter("light_exempt", 1.0)
	return m


static var _ripple_shader: Shader = null
const RIPPLE_SHADER_PATH := "res://shaders/surface_ripple.gdshader"
static var _ripple_mat: ShaderMaterial = null

static func _get_ripple_shader() -> Shader:
	if _ripple_shader == null:
		_ripple_shader = load(RIPPLE_SHADER_PATH) as Shader
	return _ripple_shader


static func make_surface_ripple(color: Color = Color(0.86, 0.92, 0.96, 0.55)) -> ShaderMaterial:
	if _ripple_mat != null:
		return _ripple_mat
	_ripple_mat = ShaderMaterial.new()
	_ripple_mat.shader = _get_ripple_shader()
	_ripple_mat.set_shader_parameter("ripple_color", color)
	return _ripple_mat


static var _glass_shader: Shader = null
const GLASS_SHADER_PATH := "res://shaders/glass.gdshader"
static var _glass_mat: ShaderMaterial = null

static var _glass_shape_id: float = -1.0
static var _glass_water_y: float = -1.0


static func make_glass(shape_id: float, water_y: float) -> ShaderMaterial:
	if _glass_mat == null:
		_glass_shader = load(GLASS_SHADER_PATH) as Shader
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = _glass_shader
	# Metal screen_texture samples are often black — skip on macOS and
	# compensate with a stronger room fresnel/rim so glass doesn't go flat.
	var mac: bool = OS.get_name() == "macOS"
	_glass_mat.set_shader_parameter("screen_reflection", 0.0 if mac else 0.22)
	_glass_mat.set_shader_parameter("caustic_band", 0.48)
	_glass_mat.set_shader_parameter("fingerprint_strength", 0.16)
	if mac:
		_glass_mat.set_shader_parameter("reflection_strength", 0.58)
		_glass_mat.set_shader_parameter("rim_chrome", 0.78)
		_glass_mat.set_shader_parameter("rim_brightness", 0.48)
	if not is_equal_approx(_glass_shape_id, shape_id) or not is_equal_approx(_glass_water_y, water_y):
		_glass_mat.set_shader_parameter("tank_shape_id", shape_id)
		_glass_mat.set_shader_parameter("water_surface_y", water_y)
		_glass_shape_id = shape_id
		_glass_water_y = water_y
	return _glass_mat


static var _silicone_shader: Shader = null
static var _silicone_mat: ShaderMaterial = null


static func make_silicone(style: String = "clear") -> ShaderMaterial:
	if _silicone_mat == null:
		_silicone_shader = load("res://shaders/silicone.gdshader") as Shader
		_silicone_mat = ShaderMaterial.new()
		_silicone_mat.shader = _silicone_shader
		_silicone_mat.set_shader_parameter("bead_color",
			Color(0.58, 0.60, 0.56, 0.58))
	if style == "black":
		var black: ShaderMaterial = _silicone_mat.duplicate() as ShaderMaterial
		black.set_shader_parameter("bead_color", Color(0.12, 0.13, 0.14, 0.72))
		return black
	if style == "clear":
		return _silicone_mat
	var tinted: ShaderMaterial = _silicone_mat.duplicate() as ShaderMaterial
	tinted.set_shader_parameter("bead_color", Color(0.58, 0.60, 0.56, 0.58))
	return tinted


static var _trans_shader: Shader = null
static var _trans_cache: Dictionary = {}
static var _mouthbrood_cache: Dictionary = {}


static func make_mouthbrood_bulge(color: Color) -> ShaderMaterial:
	var key: Color = Color(snappedf(color.r, 0.04), snappedf(color.g, 0.04), snappedf(color.b, 0.04))
	if _mouthbrood_cache.has(key):
		return _mouthbrood_cache[key]
	var m: ShaderMaterial = make_fauna(color)
	_cache_put_bounded(_mouthbrood_cache, key, m)
	return m


static func make_translucent(color: Color) -> ShaderMaterial:
	var key: Color = Color(snappedf(color.r, 0.02), snappedf(color.g, 0.02), snappedf(color.b, 0.02), snappedf(color.a, 0.05))
	if _trans_cache.has(key):
		return _trans_cache[key]
	if _trans_shader == null:
		_trans_shader = load("res://shaders/voxel_translucent.gdshader") as Shader
	var m := ShaderMaterial.new()
	m.shader = _trans_shader
	m.set_shader_parameter("albedo", color)
	_cache_put_bounded(_trans_cache, key, m)
	return m


static func get_bubble_material() -> ShaderMaterial:
	return make_bubble()


static var _plant_bounce: float = 0.0
static var _spectrum_bias: float = 0.5


static func set_moon_pool(xz: Vector2, amount: float) -> void:
	var pool: float = clampf(amount, 0.0, 1.0)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("moon_pool_xz", xz)
			mat.set_shader_parameter("moon_pool", pool)


static func set_dawn_band(amount: float) -> void:
	var band: float = clampf(amount, 0.0, 1.0)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("dawn_top", band)
	for mat in _live_fauna_mm_mats():
		if is_instance_valid(mat):
			mat.set_shader_parameter("dawn_top", band)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("dawn_top", band)
	for mat in _live_foliage_mm_mats():
		if is_instance_valid(mat):
			mat.set_shader_parameter("dawn_top", band)


# VISUAL_TRUTH #243 — mucous sheen strength tracks tank health_grade.
static var _last_fauna_health_grade: float = -1.0

static func update_fauna_health_grade(grade: float) -> void:
	var hg: float = clampf(grade, 0.0, 1.0)
	if absf(hg - _last_fauna_health_grade) < 0.005:
		return
	_last_fauna_health_grade = hg
	for mat in _live_fauna_mm_mats():
		if is_instance_valid(mat):
			mat.set_shader_parameter("health_grade", hg)
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("health_grade", hg)


static func set_light_response(plant_bounce: float, spectrum: float) -> void:
	_plant_bounce = clampf(plant_bounce, 0.0, 1.0)
	_spectrum_bias = clampf(spectrum, 0.0, 1.0)
	for mat in _live_fauna_mm_mats():
		if is_instance_valid(mat):
			mat.set_shader_parameter("plant_bounce", _plant_bounce)
			mat.set_shader_parameter("spectrum_bias", _spectrum_bias)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("spectrum_bias", _spectrum_bias)
	for mat in _live_foliage_mm_mats():
		if is_instance_valid(mat):
			mat.set_shader_parameter("spectrum_bias", _spectrum_bias)


static func update_aquatic_uniforms(intensity: float, light_color: Color, water_y: float,
		day_offset: float, shimmer: float) -> void:
	var foliage_intensity: float = 0.0 if _shader_perf_tier >= 2 else intensity
	for mat in _mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("aquatic_caustic_intensity", intensity)
			mat.set_shader_parameter("aquatic_light_color", light_color)
			mat.set_shader_parameter("water_surface_y", water_y)
			mat.set_shader_parameter("day_phase_offset", day_offset)
			mat.set_shader_parameter("aquatic_shimmer", shimmer)
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("aquatic_caustic_intensity", intensity)
			mat.set_shader_parameter("aquatic_light_color", light_color)
			mat.set_shader_parameter("water_surface_y", water_y)
			mat.set_shader_parameter("day_phase_offset", day_offset)
			mat.set_shader_parameter("aquatic_shimmer", shimmer)
	for mat in _live_fauna_mm_mats():
		if is_instance_valid(mat) and mat is ShaderMaterial:
			mat.set_shader_parameter("aquatic_caustic_intensity", intensity)
			mat.set_shader_parameter("aquatic_light_color", light_color)
			mat.set_shader_parameter("water_surface_y", water_y)
			mat.set_shader_parameter("day_phase_offset", day_offset)
			mat.set_shader_parameter("aquatic_shimmer", shimmer)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("aquatic_caustic_intensity", foliage_intensity)
			mat.set_shader_parameter("aquatic_light_color", light_color)
			mat.set_shader_parameter("fixture_water_top", water_y)
			mat.set_shader_parameter("day_phase_offset", day_offset)
			mat.set_shader_parameter("aquatic_shimmer", shimmer)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("aquatic_caustic_intensity", foliage_intensity)
		mat.set_shader_parameter("aquatic_light_color", light_color)
		mat.set_shader_parameter("water_surface_y", water_y)
		mat.set_shader_parameter("day_phase_offset", day_offset)
		mat.set_shader_parameter("aquatic_shimmer", shimmer)


static func update_fixture_glow(glow: float, color: Color, water_y: float,
		water_floor: float) -> void:
	for mat in _mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("tank_fixture_glow", glow)
			mat.set_shader_parameter("tank_fixture_color", color)
			mat.set_shader_parameter("fixture_water_floor", water_floor)
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("tank_fixture_glow", glow)
			mat.set_shader_parameter("tank_fixture_color", color)
			mat.set_shader_parameter("fixture_water_floor", water_floor)
	for mat in _live_fauna_mm_mats():
		if is_instance_valid(mat) and mat is ShaderMaterial:
			mat.set_shader_parameter("tank_fixture_glow", glow)
			mat.set_shader_parameter("tank_fixture_color", color)
			mat.set_shader_parameter("fixture_water_floor", water_floor)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("tank_fixture_glow", glow)
			mat.set_shader_parameter("tank_fixture_color", color)
			mat.set_shader_parameter("fixture_water_top", water_y)
			mat.set_shader_parameter("fixture_water_floor", water_floor)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("tank_fixture_glow", glow)
		mat.set_shader_parameter("tank_fixture_color", color)
		mat.set_shader_parameter("fixture_water_floor", water_floor)
	if _voxel_mm_mat != null and is_instance_valid(_voxel_mm_mat):
		_voxel_mm_mat.set_shader_parameter("tank_fixture_glow", glow)
		_voxel_mm_mat.set_shader_parameter("tank_fixture_color", color)
		_voxel_mm_mat.set_shader_parameter("fixture_water_top", water_y)
		_voxel_mm_mat.set_shader_parameter("fixture_water_floor", water_floor)


static var _foliage_mm_mats: Array[WeakRef] = []
const MATERIAL_PALETTE_META: StringName = &"voxel_palette_last"
static var _palette_globals_ready: bool = false


static func register_foliage_mm(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	for existing in _live_foliage_mm_mats():
		if existing == mat:
			return
	# Keep only a weak reference. The old hard cap silently stopped the 97th
	# living plant from receiving daylight/flow/palette updates, while strong
	# references also prevented dead per-plant materials from becoming stale.
	_foliage_mm_mats.append(weakref(mat))


static func _live_foliage_mm_mats() -> Array[ShaderMaterial]:
	var live: Array[ShaderMaterial] = []
	var kept: Array[WeakRef] = []
	for ref in _foliage_mm_mats:
		var value: Variant = ref.get_ref()
		if is_instance_valid(value) and value is ShaderMaterial:
			live.append(value as ShaderMaterial)
			kept.append(ref)
	_foliage_mm_mats = kept
	return live


# Shared MultiMesh-aware voxel material — voxel_mm.gdshader reads color from
# the per-instance MultiMesh COLOR buffer instead of an `albedo` uniform, so a
# single instance of this material is sufficient for every algae cluster +
# biofilm patch in the scene. Each entity still gets its OWN VoxelBatch (one
# MultiMeshInstance3D per cluster, one draw call), but all those batches
# point at this same material — keeping the shader pipeline compile + uniform
# cost flat regardless of how many algae are alive.
static var _voxel_mm_mat: ShaderMaterial = null

static func make_voxel_mm() -> ShaderMaterial:
	if _voxel_mm_mat == null:
		_voxel_mm_mat = ShaderMaterial.new()
		_voxel_mm_mat.shader = load("res://shaders/voxel_mm.gdshader") as Shader
	return _voxel_mm_mat


static func update_foliage_uniforms(canopy_shade: float, water_y: float, daylight: float) -> void:
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("canopy_shade", canopy_shade)
		mat.set_shader_parameter("water_surface_y", water_y)
		mat.set_shader_parameter("daylight", daylight)
	# Push daylight into node-based foliage too so the SSS rim there
	# fades at night, matching the MultiMesh variant.
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("sss_daylight", daylight)


static func update_foliage_flow(flow: Vector3, strength: float) -> void:
	var flow_dir: Vector3 = flow
	if flow_dir.length_squared() > 1e-6:
		flow_dir = flow_dir.normalized()
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("flow_dir", flow_dir)
		mat.set_shader_parameter("flow_strength", strength)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("flow_dir", flow_dir)
			mat.set_shader_parameter("flow_strength", strength)


static func update_foliage_gust(origin: Vector3, radius: float, age: float,
		direction: Vector3, strength: float) -> void:
	var packed := Vector4(origin.x, origin.y, origin.z, clampf(radius, 0.0, 8.0))
	var bounded_strength: float = clampf(strength, 0.0, 1.0)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("gust_wave", packed)
		mat.set_shader_parameter("gust_age", clampf(age, 0.0, 3.0))
		mat.set_shader_parameter("gust_direction", direction.normalized())
		mat.set_shader_parameter("gust_strength", bounded_strength)


static func update_foliage_golden_hour(warmth: float, light_direction: Vector3,
		reduced_motion: bool) -> void:
	var tier_gain: float = 0.0 if _shader_perf_tier >= 2 else 1.0
	var accessibility_gain: float = 0.42 if reduced_motion else 1.0
	var amount: float = clampf(warmth, 0.0, 1.0) * tier_gain * accessibility_gain
	var direction: Vector3 = light_direction.normalized()
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("golden_hour", amount)
		mat.set_shader_parameter("foliage_light_dir", direction)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("golden_hour", amount)
			mat.set_shader_parameter("foliage_light_dir", direction)


# Push a substrate ripple_phase value to every cached substrate_caustic
# material. World.gd advances this slowly with sim time so the sand bed's
# imprinted ripple pattern walks forward over many sim-minutes — visible
# evolution without needing per-voxel state.
static func update_substrate_ripple(phase: float, strength: float, dir: Vector2) -> void:
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("ripple_phase", phase)
			mat.set_shader_parameter("ripple_strength", strength)
			mat.set_shader_parameter("ripple_dir", dir)


# Push the substrate's "flow origin" (filter intake position) into every
# cached substrate_caustic material so the ripple shader can deepen its
# pattern near the current source. xyz = world position, w = max-radius
# gain (0 disables the system). Called from world.gd at hardscape build
# or whenever the intake position changes.
static func update_hardscape_age(age_01: float, sparkle: float) -> void:
	var age: float = clampf(age_01, 0.0, 1.0)
	var glint: float = clampf(sparkle, 0.0, 1.0)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("patina_age", age)
			mat.set_shader_parameter("scrub_sparkle", glint)


static func update_substrate_path(strength: float) -> void:
	var k: float = clampf(strength, 0.0, 1.0)
	for cache in [_sub_caustic_mat_cache, _sub_opaque_mat_cache]:
		for mat in cache.values():
			if is_instance_valid(mat):
				mat.set_shader_parameter("path_strength", k)


static func update_sand_tracks(tracks: Array) -> void:
	var packed: Array[Vector4] = []
	for i in 8:
		if i < tracks.size() and tracks[i] is Vector4:
			packed.append(tracks[i] as Vector4)
		else:
			packed.append(Vector4.ZERO)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("sand_tracks", packed)


static func update_substrate_flow_origin(origin: Vector3, gain: float) -> void:
	var v: Vector4 = Vector4(origin.x, origin.y, origin.z, gain)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("flow_origin", v)


# REAL_TANK_FIDELITY §A — push stratified soil/cap cross-section uniforms into
# every opaque substrate material (side walls at the glass are where it reads).
static func apply_substrate_strata(params: Dictionary) -> void:
	if params.is_empty():
		return
	var keys: Array[String] = [
		"bed_bottom_y", "bed_top_y", "cap_fraction", "boundary_wave", "mix_band",
		"anoxic_darken", "grain_population", "root_density", "tunnel_strength",
		"detritus_amount", "bed_age", "wet_line_y", "water_surface_y", "glass_contact",
		"gas_pocket",
		"slope_hint",
	]
	for mat in _sub_opaque_mat_cache.values():
		if not is_instance_valid(mat):
			continue
		for k in keys:
			if params.has(k):
				mat.set_shader_parameter(k, params[k])
		if params.has("soil_color"):
			mat.set_shader_parameter("soil_color", params["soil_color"])
		if params.has("cap_color"):
			mat.set_shader_parameter("cap_color", params["cap_color"])


# Push hardscape contact-AO footprints (driftwood roots, rock bases) into
# every substrate material so they darken the substrate where wood meets
# sand. Accepts an Array of Vector4 (xyz = world position, w = radius);
# the first 12 entries land in the shader's uniform array, the rest are
# silently dropped. Pass an empty array to clear AO.
static func update_substrate_contact_ao(points: Array) -> void:
	var packed: Array[Vector4] = []
	for i in 12:
		if i < points.size():
			var v_in: Variant = points[i]
			if v_in is Vector4:
				packed.append(v_in as Vector4)
				continue
		packed.append(Vector4.ZERO)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("contact_ao_points", packed)
	for mat in _sub_opaque_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("contact_ao_points", packed)


# Push the canopy shade map into every substrate material (VISUAL_DIRECTIONS
# #4). `strength` 0 clears it, and clearing must also unbind nothing — the
# shaders skip the sample entirely at 0, so a stale texture is harmless.
static func update_substrate_canopy(tex: Texture2D, bounds: Vector4,
		strength: float) -> void:
	var k: float = clampf(strength, 0.0, 1.0)
	for cache in [_sub_caustic_mat_cache, _sub_opaque_mat_cache]:
		for mat in cache.values():
			if not is_instance_valid(mat):
				continue
			mat.set_shader_parameter("canopy_shade", k)
			mat.set_shader_parameter("canopy_bounds", bounds)
			if k > 0.001 and tex != null:
				mat.set_shader_parameter("canopy_density_tex", tex)


static var _leaf_shadow_gain: float = 1.0
static var _last_leaf_shadow_n: int = -1


static func _push_foliage_leaf_shadows(packed: Array, live_count: int) -> void:
	var n: int = 0 if _shader_perf_tier >= 2 else mini(live_count, 8)
	if n == 0 and _last_leaf_shadow_n == 0:
		return
	_last_leaf_shadow_n = n
	var leaf_pts: Array[Vector4] = []
	leaf_pts.resize(8)
	for i in 8:
		if i < packed.size() and packed[i] is Vector4:
			leaf_pts[i] = packed[i] as Vector4
		else:
			leaf_pts[i] = Vector4.ZERO
	var gain: float = 0.0 if _shader_perf_tier >= 2 else _leaf_shadow_gain
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("leaf_shadow_pts", leaf_pts)
			mat.set_shader_parameter("leaf_shadow_count", n)
			mat.set_shader_parameter("leaf_shadow_gain", gain)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("leaf_shadow_pts", leaf_pts)
		mat.set_shader_parameter("leaf_shadow_count", n)
		mat.set_shader_parameter("leaf_shadow_gain", gain)


# Push soft blob-shadow casters (the nearest fish) into the substrate caustic
# material so the floor darkens beneath swimming fish. Same packing convention
# as contact AO: Array of Vector4 (xyz = world position, w = radius). Only the
# top-face caustic material reads these. Pass an empty array to clear.
static func update_substrate_blob_shadows(points: Array, dusk: float = 0.0) -> void:
	var packed: Array[Vector4] = []
	packed.resize(32)
	for i in 32:
		if i < points.size() and points[i] is Vector4:
			packed[i] = points[i] as Vector4
		else:
			packed[i] = Vector4.ZERO
	var blob_tex: ImageTexture = _blob_shadow_texture(packed)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("blob_shadow_points", packed)
			mat.set_shader_parameter("shadow_dusk", clampf(dusk, 0.0, 1.0))
			if blob_tex != null:
				if mat.get_shader_parameter("blob_shadow_tex") != blob_tex:
					mat.set_shader_parameter("blob_shadow_tex", blob_tex)
				mat.set_shader_parameter("blob_shadow_tex_count", mini(points.size(), 16))
	_push_foliage_leaf_shadows(packed, points.size())


# ---- Global occluder field (VISUAL_DIRECTIONS #4) --------------------------
#
# Same packed-sphere convention as the substrate blob buffer, promoted to a
# shader global so every surface that samples the light can sample what blocks
# it. Until this existed, shadow casting in the whole project reached exactly
# one surface — the substrate — and nothing in the tank cast onto anything
# else.
const OCCLUDER_SLOTS: int = 16
static var _occluder_img: Image = null
static var _occluder_tex: ImageTexture = null


# `points` is (world position, radius) spheres, most important first — the
# first OCCLUDER_SLOTS are kept and the rest dropped. `gain` 0 disables the
# whole path in-shader.
static func publish_occluders(points: Array, gain: float) -> void:
	var live: int = 0
	if _occluder_img == null:
		_occluder_img = Image.create(OCCLUDER_SLOTS, 1, false, Image.FORMAT_RGBAF)
	for i in OCCLUDER_SLOTS:
		var p: Vector4 = Vector4.ZERO
		if i < points.size() and points[i] is Vector4:
			p = points[i]
		if p.w > 0.001:
			live = i + 1
		_occluder_img.set_pixel(i, 0, Color(p.x, p.y, p.z, p.w))
	if _occluder_tex == null:
		_occluder_tex = ImageTexture.create_from_image(_occluder_img)
		RenderingServer.global_shader_parameter_set("iaq_occluder_tex", _occluder_tex)
	else:
		_occluder_tex.update(_occluder_img)
	RenderingServer.global_shader_parameter_set(
		"iaq_occluder_info",
		Vector4(float(live), clampf(gain, 0.0, 1.0), 0.0, 0.0))


static func disable_occluders() -> void:
	RenderingServer.global_shader_parameter_set(
		"iaq_occluder_info", Vector4(0.0, 0.0, 0.0, 0.0))


# Merge the tank's shadow casters into one list, most legible first.
#
# Order matters because the field is capped at OCCLUDER_SLOTS: fish move and a
# moving shadow is the one the eye follows, plant crowns are the largest and
# most constant blockers, hardscape is already partly handled by the substrate
# contact-AO bake and so goes last.
static func merge_occluders(fish: Array, crowns: Array, hardscape: Array) -> Array:
	var out: Array = []
	for group in [fish, crowns, hardscape]:
		for v in group:
			if out.size() >= OCCLUDER_SLOTS:
				return out
			if v is Vector4 and (v as Vector4).w > 0.001:
				out.append(v)
	return out


static var _blob_shadow_img: Image = null
static var _blob_shadow_tex: ImageTexture = null


static func _blob_shadow_texture(points: Array[Vector4]) -> ImageTexture:
	# PERFORMANCE_UNTHROTTLED #84 — pack live blob casters into one reused 16×1 data texture.
	if _blob_shadow_img == null:
		_blob_shadow_img = Image.create(16, 1, false, Image.FORMAT_RGBAF)
	for i in 16:
		var p: Vector4 = points[i] if i < points.size() else Vector4.ZERO
		_blob_shadow_img.set_pixel(i, 0, Color(p.x, p.y, p.z, p.w))
	if _blob_shadow_tex == null:
		_blob_shadow_tex = ImageTexture.create_from_image(_blob_shadow_img)
	else:
		_blob_shadow_tex.update(_blob_shadow_img)
	return _blob_shadow_tex


static var _last_sun_shadow_offset: Vector2 = Vector2(999.0, 999.0)


static func update_substrate_sun_shadow(sun_offset: Vector2) -> void:
	if sun_offset.distance_squared_to(_last_sun_shadow_offset) < 0.000004:
		return
	_last_sun_shadow_offset = sun_offset
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("sun_shadow_offset", sun_offset)


static func update_substrate_shadow_clarity(clarity: float) -> void:
	var c := clampf(clarity, 0.0, 1.0)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("shadow_clarity", c)


static func update_substrate_shadow_choreo(
		gain: float,
		flash: float,
		calm: float,
		beat_pulse: float = 0.0) -> void:
	_leaf_shadow_gain = clampf(gain, 0.0, 1.5)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("leaf_shadow_gain", _leaf_shadow_gain if _shader_perf_tier < 2 else 0.0)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("leaf_shadow_gain", _leaf_shadow_gain if _shader_perf_tier < 2 else 0.0)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("blob_shadow_gain", clampf(gain, 0.0, 1.5))
			mat.set_shader_parameter("blob_shadow_flash", clampf(flash, 0.0, 1.0))
			mat.set_shader_parameter("shadow_calm", clampf(calm, 0.0, 1.0))
			mat.set_shader_parameter("caustic_beat_pulse", clampf(beat_pulse, 0.0, 1.0))


# Update SSS rim strength on every foliage material (both node-based and
# MultiMesh). Wires into TankConfig's plant_sss_strength field so the rim
# brightens/dims as the player tunes it.
static func update_foliage_sss(strength: float) -> void:
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			mat.set_shader_parameter("sss_strength", strength)
	for mat in _live_foliage_mm_mats():
		mat.set_shader_parameter("sss_strength", strength)


static func _ensure_palette_globals() -> void:
	if _palette_globals_ready:
		return
	# global_shader_parameter_get_list() is editor-only; project.godot [shader_globals]
	# registers these at startup. Runtime only pushes values via set().
	_palette_globals_ready = true


static func _vec4_palette(p: Dictionary) -> Vector4:
	return Vector4(float(p.get("hue", 0.0)), float(p.get("sat", 1.0)),
		float(p.get("warmth", 0.0)), float(p.get("val", 1.0)))


static func _push_palette_globals(fauna_p: Dictionary, foliage_p: Dictionary,
		hardscape_p: Dictionary, sub_p: Dictionary, water_p: Dictionary) -> void:
	_ensure_palette_globals()
	RenderingServer.global_shader_parameter_set("iaq_palette_fauna", _vec4_palette(fauna_p))
	RenderingServer.global_shader_parameter_set("iaq_palette_foliage", _vec4_palette(foliage_p))
	RenderingServer.global_shader_parameter_set("iaq_palette_hardscape", _vec4_palette(hardscape_p))
	RenderingServer.global_shader_parameter_set("iaq_palette_substrate", _vec4_palette(sub_p))
	RenderingServer.global_shader_parameter_set("iaq_palette_water", _vec4_palette(water_p))


# ---- Water column ------------------------------------------------------------
#
# Pushed as two global uniforms (see palette_tint.gdshaderinc) so every in-tank
# shader picks it up from one write per change instead of a per-material loop.
#
# Absorption coefficients are the shape of real freshwater attenuation, scaled
# for a tank-sized world rather than an ocean: red an order of magnitude
# stronger than blue. Tannins push the whole curve up and swing the residue
# amber; turbidity mostly adds in-scatter, which is what makes a hazy tank read
# as milky rather than dark.
# Ratios follow real freshwater attenuation (red ~6x blue); magnitudes are
# tuned for a tank-sized path so a near fish loses ~8% of its red and the
# substrate ~20%, rather than the whole scene going cyan. See
# smoke_water_column.gd, which pins the resulting curve.
const WATER_ABSORB_CLEAR: Vector3 = Vector3(0.0350, 0.0117, 0.0105)
# Tannin-stained water flips the curve: blue and green are absorbed hardest,
# and what survives is amber. That is blackwater.
const WATER_ABSORB_TANNIN: Vector3 = Vector3(0.0160, 0.0270, 0.0480)
const WATER_BODY_CLEAR: Vector3 = Vector3(0.075, 0.145, 0.155)
const WATER_BODY_TANNIN: Vector3 = Vector3(0.150, 0.095, 0.045)
const WATER_EXTINCTION_DEFAULT: float = 0.62
# VISUAL_DIRECTIONS #11 — how far the depth half of the light path is
# stretched before extinction is applied. See iaq_water_depth in
# palette_tint.gdshaderinc for why this is separate from strength.
#
# 2.6 takes the surface-to-substrate red gradient from ~9% to ~20% and the
# in-scatter wash from 6.5% to ~20%, which is the difference between a depth
# cue you can measure and one you can see. It scales the depth term only, so
# the horizontal wash — the thing that turns the tank cyan when `strength`
# is raised instead — is untouched.
const WATER_DEPTH_GAIN_DEFAULT: float = 2.6
# In-water view-path gain (iaq_water_depth.y). The view half of the light path
# is now measured in water — fragment to the tank wall the camera looks through
# — rather than approximated from camera distance, so it is 0 at the front glass
# and the full tank depth at the back wall. 2.4 puts the back wall of an 8-deep
# tank at ~68% red / ~93% blue transmittance with ~23% in-scatter: the far side
# of the tank visibly recedes into blue-green while the front stays crisp.
const WATER_VIEW_GAIN_DEFAULT: float = 2.4


const WATER_BODY_REEF: Vector3 = Vector3(0.08, 0.24, 0.42)


# Pure: water state in, the two packed uniforms out. Split from the push so it
# can be asserted headlessly — the dummy renderer does not store globals, so
# reading them back after a set() returns null.
# Returns [absorb_rgb + strength, body_rgb + surface_y].
static func water_column_uniforms(surface_y: float, strength: float,
		tannins: float = 0.0, turbidity: float = 0.0,
		is_reef: bool = false) -> Array:
	var t: float = clampf(tannins, 0.0, 1.0)
	var turb: float = clampf(turbidity, 0.0, 1.0)
	var absorb: Vector3 = WATER_ABSORB_CLEAR.lerp(WATER_ABSORB_TANNIN, t)
	# Suspended solids attenuate broadly rather than selectively — a murky tank
	# reads milky, not blue.
	absorb += Vector3.ONE * turb * (0.008 if is_reef else 0.016)
	var body: Vector3 = WATER_BODY_REEF if is_reef else WATER_BODY_CLEAR.lerp(WATER_BODY_TANNIN, t)
	body = body.lerp(Vector3(0.14, 0.22, 0.30) if is_reef else Vector3(0.20, 0.21, 0.19),
		turb * (0.28 if is_reef else 0.55))
	var s: float = clampf(strength, 0.0, 2.0)
	return [
		Vector4(absorb.x, absorb.y, absorb.z, s),
		Vector4(body.x, body.y, body.z, surface_y),
	]


# Transmittance of one channel over a tank path. Mirrors the shader exactly
# (see apply_water_column in palette_tint.gdshaderinc) so the smoke can pin the
# curve the player actually sees.
const WATER_VIEW_WEIGHT: float = 0.35


static func water_transmittance(absorb_k: float, depth: float,
		view_dist: float, strength: float,
		depth_gain: float = WATER_DEPTH_GAIN_DEFAULT) -> float:
	if strength <= 0.0 or depth <= 0.0:
		return 1.0
	var path: float = depth * maxf(depth_gain, 0.01) + view_dist * WATER_VIEW_WEIGHT
	return exp(-absorb_k * path * strength)


# strength 0 disables the effect entirely (room shots, potato tier, tests).
# tank_half_w / tank_half_d publish the water volume's footprint so shaders can
# measure the in-water view path; 0 keeps the legacy camera-distance term.
static func push_water_column(surface_y: float, strength: float,
		tannins: float = 0.0, turbidity: float = 0.0,
		depth_gain: float = WATER_DEPTH_GAIN_DEFAULT,
		tank_half_w: float = 0.0, tank_half_d: float = 0.0,
		is_reef: bool = false) -> void:
	var u: Array = water_column_uniforms(surface_y, strength, tannins, turbidity, is_reef)
	RenderingServer.global_shader_parameter_set("iaq_water_absorb", u[0])
	RenderingServer.global_shader_parameter_set("iaq_water_body", u[1])
	RenderingServer.global_shader_parameter_set(
		"iaq_water_depth", water_depth_uniform(depth_gain, tank_half_w, tank_half_d))


# Pure: x = depth gain, y = in-water view gain, zw = tank half extents.
static func water_depth_uniform(depth_gain: float, tank_half_w: float,
		tank_half_d: float) -> Vector4:
	return Vector4(maxf(depth_gain, 0.01), WATER_VIEW_GAIN_DEFAULT,
		maxf(tank_half_w, 0.0), maxf(tank_half_d, 0.0))


static func disable_water_column() -> void:
	RenderingServer.global_shader_parameter_set("iaq_water_absorb", Vector4(0, 0, 0, 0))


static func _apply_palette_overlay(mat: ShaderMaterial,
		oh: float, osat: float, owarm: float, oval: float) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	mat.remove_meta(MATERIAL_PALETTE_META)
	mat.set_shader_parameter("palette_hue_shift", oh)
	mat.set_shader_parameter("palette_saturation", osat)
	mat.set_shader_parameter("palette_warmth", owarm)
	mat.set_shader_parameter("palette_value", oval)


static func _clear_palette_overlay(mat: ShaderMaterial) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	mat.remove_meta(MATERIAL_PALETTE_META)
	mat.set_shader_parameter("palette_hue_shift", 0.0)
	mat.set_shader_parameter("palette_saturation", 1.0)
	mat.set_shader_parameter("palette_warmth", 0.0)
	mat.set_shader_parameter("palette_value", 1.0)


static func _apply_palette_to_material(mat: ShaderMaterial, hue: float, sat: float,
		warmth: float, val: float) -> void:
	if mat == null or not is_instance_valid(mat):
		return
	var key: Vector4 = Vector4(hue, sat, warmth, val)
	if mat.get_meta(MATERIAL_PALETTE_META, Vector4.INF) == key:
		return
	mat.set_meta(MATERIAL_PALETTE_META, key)
	mat.set_shader_parameter("palette_hue_shift", hue)
	mat.set_shader_parameter("palette_saturation", sat)
	mat.set_shader_parameter("palette_warmth", warmth)
	mat.set_shader_parameter("palette_value", val)


static func _scaled_palette_params(cfg: Node, weight: float) -> Dictionary:
	var w: float = clampf(weight, 0.0, 1.0)
	return {
		"hue": float(cfg.material_hue_shift) * w,
		"sat": lerpf(1.0, float(cfg.material_saturation), w),
		"warmth": float(cfg.material_warmth) * w,
		"val": lerpf(1.0, float(cfg.material_value), w),
	}


static func read_albedo(mat: ShaderMaterial, fallback: Color = Color.WHITE) -> Color:
	if mat == null or not is_instance_valid(mat):
		return fallback
	var v: Variant = mat.get_shader_parameter("albedo")
	return v as Color if v is Color else fallback


static var _palette_hash: int = 0
static var _palette_pending: bool = false
static var _last_music_shimmer: float = -1.0


static func request_global_palette(cfg: Node, water_mat: ShaderMaterial = null) -> void:
	if cfg == null:
		return
	var h: int = hash("%s|%s|%s|%s" % [
		str(snappedf(float(cfg.material_hue_shift), 0.001)),
		str(snappedf(float(cfg.material_saturation), 0.001)),
		str(snappedf(float(cfg.material_warmth), 0.001)),
		str(snappedf(float(cfg.material_value), 0.001)),
	])
	if h == _palette_hash and not _palette_pending:
		return
	_palette_hash = h
	_palette_cfg_pending = cfg
	_palette_water_pending = water_mat
	if _palette_pending:
		return
	_palette_pending = true
	var st: SceneTree = Engine.get_main_loop() as SceneTree
	if st != null:
		st.process_frame.connect(_flush_palette_once, CONNECT_ONE_SHOT)


static var _palette_cfg_pending: Node = null
static var _palette_water_pending: ShaderMaterial = null


static func _flush_palette_once() -> void:
	_palette_pending = false
	apply_global_palette(_palette_cfg_pending, _palette_water_pending)


static func apply_global_palette(cfg: Node, water_mat: ShaderMaterial = null) -> void:
	if cfg == null:
		return
	var fauna_p: Dictionary = _scaled_palette_params(cfg, float(cfg.material_weight_fauna))
	var foliage_p: Dictionary = _scaled_palette_params(cfg, float(cfg.material_weight_foliage))
	var hardscape_p: Dictionary = _scaled_palette_params(cfg, float(cfg.material_weight_hardscape))
	var sub_p: Dictionary = _scaled_palette_params(cfg, float(cfg.material_weight_substrate))
	var water_p: Dictionary = _scaled_palette_params(cfg, float(cfg.material_weight_water))
	_push_palette_globals(fauna_p, foliage_p, hardscape_p, sub_p, water_p)
	# Globals + palette_category on voxel.gdshader — clear per-mat overlays only.
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	for mat in _live_foliage_mm_mats():
		_clear_palette_overlay(mat)
	for mat in _mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	for mat in _room_mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	if _voxel_mm_mat != null and is_instance_valid(_voxel_mm_mat):
		_clear_palette_overlay(_voxel_mm_mat)
	for mat in _sub_opaque_mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	for mat in _sub_caustic_mat_cache.values():
		if is_instance_valid(mat):
			_clear_palette_overlay(mat as ShaderMaterial)
	if water_mat != null and is_instance_valid(water_mat):
		_clear_palette_overlay(water_mat)


# Music-sync overlay — stacks on top of the global palette while a track drives
# the tank. Fauna + foliage get the full tint; hardscape/substrate a gentler wash.
static func apply_music_sync_overlay(overlay: Dictionary, shimmer: float) -> void:
	var oh: float = float(overlay.get("hue", 0.0))
	var osat: float = float(overlay.get("sat", 1.0))
	var owarm: float = float(overlay.get("warmth", 0.0))
	var oval: float = float(overlay.get("val", 1.0))
	for mat in _fauna_mat_cache.values():
		if is_instance_valid(mat):
			_apply_palette_overlay(mat, oh, osat, owarm, oval)
			if absf(shimmer - _last_music_shimmer) > 0.02:
				mat.set_shader_parameter("aquatic_shimmer", shimmer)
				_last_music_shimmer = shimmer
	for mat in _foliage_mat_cache.values():
		if is_instance_valid(mat):
			_apply_palette_overlay(mat, oh * 0.65, lerpf(1.0, osat, 0.7),
				owarm * 0.5, lerpf(1.0, oval, 0.7))
	for mat in _live_foliage_mm_mats():
		_apply_palette_overlay(mat, oh * 0.65, lerpf(1.0, osat, 0.7),
			owarm * 0.5, lerpf(1.0, oval, 0.7))


# PERFORMANCE_REALTIME #64 — load + pre-draw hot shader variants on the menu.
static var _shader_warm_done: bool = false


static func warm_shader_variants(cfg: Node = null) -> void:
	if _shader_warm_done:
		return
	_shader_warm_done = true
	_warm_shaders_cpu(cfg)
	_ShaderWarmCapture.replay_warm()
	if DisplayServer.get_name() == "headless":
		return
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var warm := ShaderGpuWarm.new()
	tree.root.call_deferred("add_child", warm)


static func _warm_shaders_cpu(cfg: Node = null) -> void:
	_get_shader()
	_ShaderWarmCapture.record("voxel")
	make(Color8(100, 120, 90))
	_ShaderWarmCapture.record("fauna")
	make_fauna(Color(0.55, 0.42, 0.32))
	make_fauna_mm()
	make_fauna_skinned()
	make_foliage(Color(0.42, 0.72, 0.36))
	make_flower_foliage(Color(0.92, 0.55, 0.68))
	make_substrate_opaque(Color8(82, 62, 44))
	var sub_caustic: ShaderMaterial = make_substrate_caustic(Color8(92, 72, 52))
	_BakedCaustics.apply_to_material(sub_caustic, _shader_perf_tier)
	_ShaderWarmCapture.record("substrate_caustic")
	make_water(Color(0.22, 0.52, 0.62), Color(0.06, 0.16, 0.28), 0.0, 12.0)
	_ShaderWarmCapture.record("water")
	make_surface_ripple()
	make_bubble()
	make_glass(0.0, 12.0)
	make_emissive(Color(1.0, 0.9, 0.72))
	make_translucent(Color(0.5, 0.8, 0.9, 0.42))
	make_room(Color8(140, 130, 120))
	if cfg != null:
		apply_global_palette(cfg)
	else:
		var tree: SceneTree = Engine.get_main_loop() as SceneTree
		if tree != null and tree.root != null:
			var tank_cfg: Node = AppServices.tank_config()
			if tank_cfg != null:
				apply_global_palette(tank_cfg)


class ShaderGpuWarm extends Node:
	func _ready() -> void:
		call_deferred("_draw_warm")


	func _draw_warm() -> void:
		var vp := SubViewport.new()
		vp.size = Vector2i(8, 8)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.disable_3d = false
		add_child(vp)
		var root3d := Node3D.new()
		vp.add_child(root3d)
		var cam := Camera3D.new()
		cam.current = true
		cam.position = Vector3(0.0, 0.0, 4.0)
		root3d.add_child(cam)
		var box := BoxMesh.new()
		box.size = Vector3(0.4, 0.4, 0.4)
		var mats: Array[ShaderMaterial] = [
			VoxelMat.make(Color8(100, 120, 90)),
			VoxelMat.make_fauna_mm(),
			VoxelMat.make_foliage(Color(0.42, 0.72, 0.36)),
			VoxelMat.make_surface_ripple(),
			VoxelMat.make_water(Color(0.22, 0.52, 0.62), Color(0.06, 0.16, 0.28), 0.0, 12.0),
		]
		var x: float = -4.0
		for mat in mats:
			var mi := MeshInstance3D.new()
			mi.mesh = box
			mi.material_override = mat
			mi.position = Vector3(x, 0.0, 0.0)
			root3d.add_child(mi)
			x += 2.0
		await get_tree().process_frame
		await get_tree().process_frame
		queue_free()
