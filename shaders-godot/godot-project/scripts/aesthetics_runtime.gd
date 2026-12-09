# Pure-visual helpers — biotope palettes, health grade, beauty defaults, colorblind LUTs.
class_name AestheticsRuntime
extends RefCounted

const PALETTE_NAMES: Array[String] = [
	"planted", "blackwater", "hard_alkaline", "amazon_clearwater",
	"tanganyika_rock", "asian_peat", "temperate", "brackish", "reef",
]

const PLANTED_PALETTE: Array[String] = [
	"0b1a22","163040","23475a","356379","4b8095","69a1b3","92c3d0","c5e2e7",
	"10261d","1b3d2e","2c5f47","3f7c50","5a975c","7ab372","a4cf8c","d5e5ad",
	"1a120c","2c1f15","432f1f","5d4128","785538","95714e","b18f6a","cdb088",
	"161c1d","222b2d","313e40","435456","586d6f","718789","8ea3a4","b3c4c3",
	"ffffff","e0eef2","b9d6df","cf5353","df9648","e5c86b","348875","4b67bf",
	"8053a1","bc5a88","4a423b","675d53","867b6f","a89d8f","000000","f8f4e0",
]


# First-launch curated look (#99). Does not override saved render prefs once applied.
const BEAUTY_DEFAULTS: Dictionary = {
	"render_width": 512,
	"render_height": 288,
	"outline_strength": 0.16,
	"creature_outline_strength": 0.38,
	"dither_strength": 0.72,
	"dither_region_aware": true,
	"dither_world_lock": true,
	"room_dither_scale": 0.35,
	"palette_bank_lock": true,
	"pp_vignette_strength": 0.26,
	"pp_vignette_falloff": 1.55,
	"pp_bloom_strength": 0.72,
	"pp_bloom_threshold": 0.70,
	"film_grain_strength": 0.0,
	"camera_fov": 45.0,
	"lighting_preset": "sunset",
	"sunset_drama": 0.82,
	"light_caustics": true,
}


static func apply_first_launch_defaults(cfg: Node) -> void:
	if cfg == null or bool(cfg.get("beauty_defaults_applied")):
		return
	for key: String in BEAUTY_DEFAULTS:
		cfg.set(key, BEAUTY_DEFAULTS[key])
	cfg.set("beauty_defaults_applied", true)
	cfg.set("render_look", "pixel")
	if cfg.has_method("apply_lighting_preset"):
		cfg.apply_lighting_preset(String(BEAUTY_DEFAULTS["lighting_preset"]))


# Extended biotope key — maps tank preset strings to one of the 48-color LUTs.
static func biotope_palette_key(cfg: Variant) -> String:
	if cfg == null:
		return "planted"
	var named := ""
	if cfg is Dictionary:
		named = String((cfg as Dictionary).get("palette_name", ""))
	elif cfg.has_method("get"):
		var nv: Variant = cfg.get("palette_name")
		if nv != null:
			named = String(nv)
	if PALETTE_NAMES.has(named):
		return named
	if named.begins_with("user:") and palette_file_ok(named.substr(5)) \
			and not read_hex_palette(named.substr(5)).is_empty():
		return named
	if named.begins_with("built:") and palette_file_ok(named.substr(6)) \
			and not read_builtin_palette(named.substr(6)).is_empty():
		return named
	var preset_l := ""
	if cfg is Dictionary:
		preset_l = String((cfg as Dictionary).get("tank_preset", "")).to_lower()
	else:
		var pv: Variant = cfg.get("tank_preset") if cfg.has_method("get") else null
		if pv != null:
			preset_l = String(pv).to_lower()
		if cfg.has_method("current_tank_preset"):
			var p: Variant = cfg.current_tank_preset()
			if p is Dictionary:
				var pd: Dictionary = p
				if bool(pd.get("is_saltwater", false)):
					return "reef"
				var tags: Variant = pd.get("tags", [])
				if tags is Array:
					for t in tags:
						var ts := String(t).to_lower()
						if ts.find("reef") != -1 or ts.find("marine") != -1:
							return "reef"
						if ts.find("brackish") != -1:
							return "brackish"
						if ts.find("temperate") != -1 or ts.find("cold") != -1:
							return "temperate"
	return biotope_palette_key_from_preset(preset_l)


static func biotope_palette_key_from_preset(preset_l: String) -> String:
	preset_l = preset_l.to_lower()
	if preset_l.find("reef") != -1 or preset_l.find("polyp") != -1 \
			or preset_l.find("marine") != -1 or preset_l.find("salt") != -1:
		return "reef"
	if preset_l.find("brackish") != -1 or preset_l.find("estuary") != -1:
		return "brackish"
	if preset_l.find("tanganyika") != -1 or preset_l.find("malawi") != -1 \
			or preset_l.find("rift") != -1 or preset_l.find("cichlid") != -1:
		return "tanganyika_rock"
	if preset_l.find("amazon") != -1 or preset_l.find("discus") != -1 \
			or preset_l.find("angelfish") != -1 or preset_l.find("clearwater") != -1:
		return "amazon_clearwater"
	if preset_l.find("blackwater") != -1 or preset_l.find("tannin") != -1:
		return "blackwater"
	if preset_l.find("peat") != -1 or preset_l.find("betta") != -1 \
			or preset_l.find("rice") != -1 or preset_l.find("asian") != -1:
		return "asian_peat"
	if preset_l.find("temperate") != -1 or preset_l.find("goldfish") != -1 \
			or preset_l.find("koi") != -1 or preset_l.find("cold") != -1:
		return "temperate"
	if preset_l.find("alkaline") != -1 or preset_l.find("hard") != -1:
		return "hard_alkaline"
	return "planted"


static func fauna_saturation_mult(key: String) -> float:
	match key:
		"blackwater", "asian_peat":
			# Slightly hotter accents so eyes/fins stay readable through tea
			# water (HOLISTIC #048) without neon.
			return 1.26
		"reef", "hard_alkaline", "amazon_clearwater":
			return 1.36
		"tanganyika_rock", "brackish":
			return 1.22
		"temperate":
			return 1.14
		_:
			return 1.30


# HOLISTIC #048 — blackwater contrast: tea-colored depth without treating a
# healthy tannin tank as universal murk. Applied when biotope key is blackwater
# (or asian_peat sibling). Empty dict for other biotopes.
static func blackwater_contrast_bundle(biotope_key: String) -> Dictionary:
	var key: String = biotope_key.strip_edges().to_lower()
	if key != "blackwater" and key != "asian_peat":
		return {}
	return {
		# Slightly softer master extinction so near fauna keep local contrast.
		"extinction_scale": 0.88,
		# Stronger vertical tea gradient (depth half only — see iaq_water_depth).
		"depth_legibility": 3.15,
		# Environment affinity bump when the room profile is shy.
		"tannin_affinity_min": 0.22,
		# Fauna sat already via fauna_saturation_mult; keep a highlight floor
		# hint for post / capture docs (not a second desat path).
		"highlight_preserve": 0.82,
		"water_character": "tea-stained depth; healthy amber column, not poor clarity",
	}


# HOLISTIC #042 — document which grades share the aquarium palette lock and
# which are evaluated separately (UI / explicit alternate modes).
static func palette_lock_contract() -> Dictionary:
	return {
		"aquarium_modes": ["day", "night", "care", "outline", "photo"],
		"alternate_modes": ["duotone"],
		"excluded_from_aquarium_lock": ["ui", "hud", "chrome"],
		"final_stage": "palette_quantize.palette_lock / snap_to_palette",
		"photo_keeps_lock": true,
	}


# HOLISTIC #046 — CPU mirror of protect_color_identity in palette_tint.gdshaderinc.
# Representative red/blue/yellow/green swatches must keep channel leadership
# after a tint stack (biotope sat × material × warmth).
static func protect_color_identity(before: Color, after: Color) -> Color:
	var bmax: float = maxf(maxf(before.r, before.g), before.b)
	var amax: float = maxf(maxf(after.r, after.g), after.b)
	if bmax < 0.02 or amax < 0.02:
		return after
	var bi: int = _dominant_channel(before)
	var ai: int = _dominant_channel(after)
	var before_yellow: bool = _is_yellow_lead(before)
	var after_yellow: bool = _is_yellow_lead(after)
	if bi == ai or (before_yellow and after_yellow):
		return after
	var pull: float = 0.55
	return Color(
		lerpf(after.r, before.r * (amax / bmax), pull),
		lerpf(after.g, before.g * (amax / bmax), pull),
		lerpf(after.b, before.b * (amax / bmax), pull),
		after.a)


static func _dominant_channel(c: Color) -> int:
	if _is_yellow_lead(c):
		return 3
	if c.g >= c.r and c.g >= c.b:
		return 1
	if c.b >= c.r and c.b >= c.g:
		return 2
	return 0


static func _is_yellow_lead(c: Color) -> bool:
	return c.r > 0.15 and c.g > 0.15 \
		and absf(c.r - c.g) < 0.14 \
		and c.b < minf(c.r, c.g) * 0.88


# Soften stacked sat×val so a material grade on already-boosted fauna does not
# crush chroma identity (HOLISTIC #046).
static func compose_tint_sat_val(sat_a: float, val_a: float,
		sat_b: float = 1.0, val_b: float = 1.0) -> Vector2:
	var sat: float = clampf(sat_a * sat_b, 0.55, 1.45)
	var val: float = clampf(val_a * val_b, 0.70, 1.30)
	# When both axes move together, ease saturation so value loss does not
	# double-desaturate reds into mud.
	if absf(val - 1.0) > 0.06 and sat > 1.0:
		sat = lerpf(1.0, sat, 0.82)
	elif absf(val - 1.0) > 0.06 and sat < 1.0:
		sat = lerpf(1.0, sat, 0.82)
	return Vector2(sat, val)


# 1 = thriving/clear, 0 = stressed/murky — drives palette health grade.
static func health_grade_from_transmittance(transmittance: float) -> float:
	# Cycled tanks sit ~0.88–0.98; map so healthy water reads as grade 1.0 (#9).
	return clampf((transmittance - 0.72) / 0.26, 0.0, 1.0)


# ---- Tank health as a picture (VISUAL_DIRECTIONS #14) ----------------------
#
# THE PROBLEM. The entire visual response to tank health was
# health_grade_from_transmittance() — water clarity, and nothing else — driving
# a 4% cool shift and at most a 38% desaturation. A capture of a tank that had
# suffered total fish extirpation, a shrimp-colony collapse and an algae bloom
# rendered indistinguishable from a thriving one. Two "Population collapse"
# toasts on screen were the only way to know.
#
# Clarity is the wrong sole input because a tank can die perfectly clear: a
# heater failure or an ammonia spike kills the stock without clouding the
# water. So health reads from four independent signals, and the WORST of them
# leads rather than the average — one catastrophic axis should not be diluted
# by three healthy ones.
#
# Weights are deliberately not equal. Fauna loss is the thing a keeper grieves;
# algae is ugly but survivable; clarity and plant vigour are slow indicators.
const HEALTH_WEIGHTS: Dictionary = {
	"clarity": 0.22,
	"fauna": 0.34,
	"algae": 0.20,
	"plants": 0.24,
}
# How much the worst single axis is allowed to pull the blended grade down.
# 0 = pure weighted mean, 1 = the grade IS the worst axis.
const HEALTH_WORST_PULL: float = 0.55


# Each argument is already 0..1 where 1 is healthy.
#   clarity   water transmittance, remapped by health_grade_from_transmittance
#   fauna     live stock against what the tank should carry
#   algae     1 - algae crowding
#   plants    plant vigour / biomass against capacity
static func health_grade_from_state(clarity: float, fauna: float,
		algae_ok: float, plants: float) -> float:
	var axes: Dictionary = {
		"clarity": clampf(clarity, 0.0, 1.0),
		"fauna": clampf(fauna, 0.0, 1.0),
		"algae": clampf(algae_ok, 0.0, 1.0),
		"plants": clampf(plants, 0.0, 1.0),
	}
	var mean: float = 0.0
	var worst: float = 1.0
	for key: String in axes:
		mean += float(axes[key]) * float(HEALTH_WEIGHTS[key])
		worst = minf(worst, float(axes[key]))
	return clampf(lerpf(mean, worst, HEALTH_WORST_PULL), 0.0, 1.0)


static func ambient_breath(t: float, calm: float = 1.0) -> float:
	return sin(t * 0.35) * 0.012 * clampf(calm, 0.0, 1.0)


# Remap accent slots for color-vision variants while keeping the 48-index layout.
static func cvd_rows(mode: String) -> Array:
	match mode:
		"protan":
			return [
				Vector3(0.152, 1.053, -0.205),
				Vector3(0.115, 0.786, 0.099),
				Vector3(-0.004, -0.048, 1.052),
			]
		"deutan":
			return [
				Vector3(0.367, 0.861, -0.228),
				Vector3(0.280, 0.673, 0.047),
				Vector3(-0.012, 0.043, 0.969),
			]
		"tritan":
			return [
				Vector3(1.256, -0.077, -0.179),
				Vector3(-0.078, 0.931, 0.148),
				Vector3(0.005, 0.691, 0.304),
			]
		_:
			return [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)]


static func colorblind_option_index(mode: String) -> int:
	match mode:
		"protan":
			return 1
		"deutan":
			return 2
		"tritan":
			return 3
		_:
			return 0


static func colorblind_palette_for_index(idx: int) -> String:
	match idx:
		1:
			return "protan"
		2:
			return "deutan"
		3:
			return "tritan"
		_:
			return "none"


static func apply_colorblind_palette_index(idx: int, apply_root: Node, persist: bool = true) -> void:
	var tc: Node = apply_root.get_node_or_null("/root/TankConfig") if apply_root != null else null
	if tc == null:
		var ml := Engine.get_main_loop()
		if ml is SceneTree:
			tc = (ml as SceneTree).root.get_node_or_null("/root/TankConfig")
	if tc != null:
		tc.set("colorblind_palette", colorblind_palette_for_index(idx))
		if persist and tc.has_method("request_save_to_disk"):
			tc.call("request_save_to_disk")
	if apply_root != null and apply_root.has_method("_apply_render_config"):
		apply_root.call("_apply_render_config")


static func remap_palette_hexes(hexes: Array, mode: String) -> Array:
	if mode == "none" or mode.is_empty():
		return hexes
	var out: Array = []
	out.resize(hexes.size())
	for i in hexes.size():
		var c := Color.from_string("#" + String(hexes[i]), Color.BLACK)
		var h: float = c.h
		var s: float = c.s
		var v: float = c.v
		match mode:
			"protan":
				if h < 0.08 or h > 0.92:
					h = lerpf(h, 0.08, 0.55)
					s = clampf(s * 0.85, 0.0, 1.0)
				elif h > 0.45 and h < 0.72:
					v = clampf(v * 1.06, 0.0, 1.0)
			"deutan":
				if h > 0.22 and h < 0.48:
					h = lerpf(h, 0.12, 0.45)
					s = clampf(s * 0.82, 0.0, 1.0)
			"tritan":
				if h > 0.52 and h < 0.72:
					h = lerpf(h, 0.48, 0.50)
					s = clampf(s * 0.88, 0.0, 1.0)
		out[i] = Color.from_hsv(h, s, v).to_html(false)
	return out


const SHADOW_BLUE := 240.0 / 360.0
const SHADOW_SHIFT := 15.0 / 360.0


static func cool_shadow_step(c: Color) -> Color:
	var hue := c.h
	var toward := fposmod(SHADOW_BLUE - hue + 0.5, 1.0) - 0.5
	var step := clampf(toward, -SHADOW_SHIFT, SHADOW_SHIFT)
	return Color.from_hsv(fposmod(hue + step, 1.0), c.s, c.v)


# Darkest two steps of each 8-colour ramp move 15° toward blue.
static func cool_shadow_hexes(hexes: Array) -> Array:
	var out: Array = hexes.duplicate()
	var i := 0
	while i < out.size():
		for step_i in 2:
			var idx := i + step_i
			if idx >= out.size():
				break
			var c := Color.from_string("#" + String(out[idx]), Color.BLACK)
			out[idx] = cool_shadow_step(c).to_html(false)
		i += 8
	return out


static func palette_file_ok(file_name: String) -> bool:
	if file_name.is_empty() or not file_name.ends_with(".hex"):
		return false
	if file_name.contains("/") or file_name.contains("\\") or file_name.contains(".."):
		return false
	return true


const BUILTIN_PALETTES: PackedStringArray = [
	"pond.hex", "sepia.hex", "sunset.hex", "deep_sea.hex",
	"dawn.hex", "tea.hex", "moon.hex", "coral.hex",
	"slate.hex", "bowl.hex", "lantern.hex", "moss.hex",
]


static func read_builtin_palette(file_name: String) -> Array:
	if not palette_file_ok(file_name) or not BUILTIN_PALETTES.has(file_name):
		return []
	return _read_hex_lines("res://assets/palettes/" + file_name)


static func read_hex_palette(file_name: String) -> Array:
	if not palette_file_ok(file_name):
		return []
	return _read_hex_lines("user://palettes/" + file_name)


static func _read_hex_lines(path: String) -> Array:
	var out: Array = []
	var handle := FileAccess.open(path, FileAccess.READ)
	if handle == null:
		return out
	while not handle.eof_reached() and out.size() < 64:
		var line := handle.get_line().strip_edges()
		if line.begins_with("#"):
			line = line.substr(1)
		if line.length() < 6:
			continue
		out.append(line.substr(0, 6).to_lower())
	return out


static func list_user_palettes() -> PackedStringArray:
	var names := PackedStringArray()
	var folder := DirAccess.open("user://palettes")
	if folder == null:
		return names
	folder.list_dir_begin()
	var file_name := folder.get_next()
	while file_name != "":
		if not folder.current_is_dir() and palette_file_ok(file_name):
			names.append(file_name)
		file_name = folder.get_next()
	folder.list_dir_end()
	names.sort()
	return names


static func reduce_ramps(hexes: Array, target: int) -> Array:
	if target <= 0 or target >= hexes.size():
		return hexes
	var ramp_n := ceili(float(hexes.size()) / 8.0)
	if ramp_n < 1:
		return hexes
	var base := int(float(target) / float(ramp_n))
	var extra := target - base * ramp_n
	var out: Array = []
	for r in ramp_n:
		var start := r * 8
		if start >= hexes.size():
			break
		var end := mini(start + 8, hexes.size())
		var keep := base + (1 if r < extra else 0)
		var span := end - start
		if keep >= span:
			for j in range(start, end):
				out.append(hexes[j])
			continue
		if keep < 1:
			continue
		for k in keep:
			var idx := start
			if keep > 1:
				idx = start + int(round(float(k) * float(span - 1) / float(keep - 1)))
			out.append(hexes[idx])
	return out


static func _color_channel(c: Color, axis: int) -> float:
	if axis == 0:
		return c.r
	if axis == 1:
		return c.g
	return c.b


# Median-cut a frame down to a short hex list (BEAUTY_2000 #0529).
static func median_cut_hexes(img: Image, want: int = 16) -> Array:
	var hexes: Array = []
	if img == null or img.is_empty():
		return hexes
	var limit := clampi(want, 2, 16)
	var samples: Array[Color] = []
	var step_x := maxi(1, int(float(img.get_width()) / 40.0))
	var step_y := maxi(1, int(float(img.get_height()) / 30.0))
	var y := 0
	while y < img.get_height():
		var x := 0
		while x < img.get_width():
			samples.append(img.get_pixel(x, y))
			x += step_x
		y += step_y
	if samples.is_empty():
		return hexes
	var buckets: Array = [samples]
	while buckets.size() < limit:
		var split_at := -1
		var axis := 0
		var widest := 0.0
		for bi in buckets.size():
			var colors: Array = buckets[bi]
			if colors.size() < 2:
				continue
			var lo := Color(1, 1, 1)
			var hi := Color(0, 0, 0)
			for sample in colors:
				var col: Color = sample
				lo.r = minf(lo.r, col.r)
				lo.g = minf(lo.g, col.g)
				lo.b = minf(lo.b, col.b)
				hi.r = maxf(hi.r, col.r)
				hi.g = maxf(hi.g, col.g)
				hi.b = maxf(hi.b, col.b)
			var span := hi.r - lo.r
			var channel := 0
			if hi.g - lo.g > span:
				span = hi.g - lo.g
				channel = 1
			if hi.b - lo.b > span:
				span = hi.b - lo.b
				channel = 2
			if span > widest:
				widest = span
				split_at = bi
				axis = channel
		if split_at < 0 or widest <= 0.0001:
			break
		var split_colors: Array = buckets[split_at]
		var cut_axis := axis
		split_colors.sort_custom(func(a: Color, b: Color) -> bool:
			return _color_channel(a, cut_axis) < _color_channel(b, cut_axis))
		var mid := split_colors.size() >> 1
		if mid < 1:
			mid = 1
		if mid >= split_colors.size():
			mid = split_colors.size() - 1
		buckets[split_at] = split_colors.slice(0, mid)
		buckets.append(split_colors.slice(mid, split_colors.size()))
	for group in buckets:
		var rs := 0.0
		var gs := 0.0
		var bs := 0.0
		var n := 0
		for sample in group:
			var col: Color = sample
			rs += col.r
			gs += col.g
			bs += col.b
			n += 1
		if n < 1:
			continue
		var mean := Color(rs / float(n), gs / float(n), bs / float(n))
		hexes.append(mean.to_html(false))
	return hexes


# --- Pure duotone mode ---------------------------------------------------
# Two colors, one ramp, nothing else. The whole tank render is quantized
# through this instead of the 48-slot biotope palette; palette_quantize's
# `duotone_amount` projects source luma onto the same segment so the ordered
# dither still lands between adjacent rungs (that stipple is what keeps a
# two-color image from reading as flat posterization).
#
# Ramps are [shadow, highlight] hex pairs. Entries are a plain sRGB lerp
# between them — the shader interpolates the same way, so every rung sits
# exactly on the line the shader projects onto.
const DUOTONE_RAMPS: Dictionary = {
	"moonlight": ["0a1424", "cfe8ff"],
	"handheld": ["0f380f", "9bbc0f"],
	"sepia": ["241a12", "f0dfc0"],
	"ink": ["121212", "f4f0e6"],
	"amber": ["1a0d02", "ffb347"],
}
const DUOTONE_LEVELS_MIN: int = 2
const DUOTONE_LEVELS_MAX: int = 16


static func duotone_active(mode: String) -> bool:
	return DUOTONE_RAMPS.has(mode)


# The ramp as hex entries, dark to light, or [] when duotone is off.
static func duotone_hexes(mode: String, levels: int) -> Array:
	if not duotone_active(mode):
		return []
	var ends: Array = DUOTONE_RAMPS[mode]
	var lo := Color.from_string("#" + String(ends[0]), Color.BLACK)
	var hi := Color.from_string("#" + String(ends[1]), Color.WHITE)
	var n: int = clampi(levels, DUOTONE_LEVELS_MIN, DUOTONE_LEVELS_MAX)
	var out: Array = []
	for i in n:
		out.append(lo.lerp(hi, float(i) / float(n - 1)).to_html(false))
	return out


static func apply_pixel_purity(cfg: Node) -> Dictionary:
	if cfg == null or not bool(cfg.get("pixel_purity")):
		return {}
	return {
		"dither_strength": maxf(float(cfg.dither_strength), 0.92),
		"palette_bank_lock": 1.0,
		"region_aware_dither": 1.0,
		"film_grain_strength": 0.08,
	}


# Lavish capture grade — applied briefly around F12 / signature shot (#78).
const PHOTO_MODE_GRADE: Dictionary = {
	"outline_strength": 0.18,
	"pp_bloom_strength": 0.90,
	"pp_bloom_threshold": 0.66,
	"pp_vignette_strength": 0.32,
	"selective_glow_strength": 0.72,
	"film_grain_strength": 0.05,
	"dither_strength": 0.82,
	# HOLISTIC #042 — photo preset must not bypass the final palette lock.
	"palette_lock": 1.0,
}


# The poster frame — golden hour planted tank (#100).
const SIGNATURE_SHOT: Dictionary = {
	"lighting_preset": "sunset",
	"sunset_drama": 0.92,
	"global_warmth": 0.74,
	"day_phase": 0.46,
	"outline_strength": 0.16,
	"pp_bloom_strength": 0.80,
	"pp_vignette_strength": 0.30,
	"selective_glow_strength": 0.68,
}


static func apply_photo_mode_grade(cfg: Node, on: bool) -> void:
	if cfg == null:
		return
	if on:
		# A second press used to snapshot the already-graded values, so
		# turning it off restored the blur instead of the tank.
		if not _photo_revert.is_empty():
			return
		for key: String in PHOTO_MODE_GRADE:
			_photo_revert[key] = cfg.get(key)
			cfg.set(key, PHOTO_MODE_GRADE[key])
		# Handheld drift and macro depth-of-field smear the pixel tank and
		# do not come back off. The framing mode leaves the picture alone.
		cfg.set("photo_handheld", false)
		cfg.set("photo_macro_mode", false)
		cfg.set("photo_horizon_roll_deg", 0.0)
		cfg.set("photo_sensor_noise", 0.0)
	else:
		for key: String in _photo_revert:
			cfg.set(key, _photo_revert[key])
		_photo_revert.clear()
		cfg.set("photo_handheld", false)
		cfg.set("photo_macro_mode", false)
		cfg.set("photo_horizon_roll_deg", 0.0)
		cfg.set("photo_sensor_noise", 0.0)


static var _photo_revert: Dictionary = {}


static func apply_signature_shot(cfg: Node, sim: Node) -> void:
	if cfg == null:
		return
	if cfg.has_method("apply_lighting_preset"):
		cfg.apply_lighting_preset(String(SIGNATURE_SHOT["lighting_preset"]))
	for key: String in SIGNATURE_SHOT:
		if key == "lighting_preset" or key == "day_phase":
			continue
		cfg.set(key, SIGNATURE_SHOT[key])
	if sim != null and sim.get("day_phase") != null:
		sim.day_phase = float(SIGNATURE_SHOT["day_phase"])


# UI cohesion tokens sampled from the active 48-set (#91).
static func ui_palette_tokens(hexes: Array) -> Dictionary:
	if hexes.is_empty() or hexes.size() < 40:
		return {}
	var water := Color.from_string("#" + String(hexes[4]), Color(0.3, 0.5, 0.6))
	var green := Color.from_string("#" + String(hexes[12]), Color(0.2, 0.5, 0.3))
	var accent := Color.from_string("#" + String(hexes[36]), Color(0.8, 0.3, 0.2))
	var bg_base := Color(0.06, 0.07, 0.12, 0.92)
	return {
		"bg": bg_base.lerp(water.darkened(0.88), 0.22),
		"border": Color(water.r, water.g, water.b, 0.62).lerp(Color(0.35, 0.45, 0.6, 0.55), 0.22),
		"section": green.lightened(0.35).lerp(Color(0.65, 0.80, 1.0), 0.35),
		"primary_bg": accent.darkened(0.12).lerp(Color(0.22, 0.58, 0.88), 0.42),
		"glass_tint": Color(water.r * 0.14, water.g * 0.16, water.b * 0.20, 0.58),
	}



# Pigment stays chromatic as the sculpted body catches light. White mixing
# washed intricate markings toward pastel; these are build-time display colors.
static func _step_hue(c: Color, degrees: float, toward: float) -> Color:
	var step: float = degrees / 360.0
	var delta: float = fposmod(toward - c.h + 0.5, 1.0) - 0.5
	var hue: float = fposmod(c.h + clampf(delta, -step, step), 1.0)
	return Color.from_hsv(hue, c.s, c.v, c.a)


static func fauna_highlight_color(c: Color) -> Color:
	var lifted := Color.from_hsv(c.h, c.s * 0.84, minf(1.0, c.v * 0.90 + 0.18), c.a)
	return _step_hue(lifted, 6.0, 0.14)


static func fauna_shadow_color(c: Color) -> Color:
	var dark := Color.from_hsv(c.h, c.s * 0.96, c.v * 0.53, c.a)
	return _step_hue(dark, 10.0, 0.61)


static func night_palette_color(c: Color) -> Color:
	var lum: float = c.get_luminance()
	var night := c.darkened(0.42)
	night = night.lerp(Color(night.r * 0.7, night.g * 0.82, night.b * 1.1, 1.0), 0.5)
	night = c.lerp(night, clampf(1.0 - lum * 0.6, 0.3, 1.0))
	night.a = 1.0
	return night
