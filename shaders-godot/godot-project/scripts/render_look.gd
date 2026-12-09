class_name RenderLook
extends RefCounted

# Look registry (BEAUTY_2000 #0001–#0004).
#
# Ids are saved in tank config and share codes. Renaming one needs an entry
# in MIGRATIONS. Pixel is the default and its pass shader is the quantize
# shader the game already shipped.

const MIGRATIONS: Dictionary = {}

const SHADER_IDS: Dictionary = {
	"pixel": 0,
	"watercolor": 1,
	"ink": 2,
	"gouache": 3,
	"woodblock": 4,
	"stained_glass": 5,
	"pastel": 6,
	"storybook": 7,
	"cyanotype": 8,
	"lantern": 9,
	"oil": 10,
}

const COMMON_UNIFORMS: PackedStringArray = [
	"internal_resolution",
	"palette_tint",
	"health_grade",
	"seasonal_warmth",
	"look_time",
]

const PIXEL_STYLES: Dictionary = {
	"classic": {
		"label": "Classic",
		"w": 1024, "h": 576,
		"palette_limit": 0,
		"dither_pattern": 0,
		"dither_pattern_water": -1,
		"dither_pattern_substrate": -1,
		"dither_pattern_room": -1,
		"dither_angle": 0.0,
		"dither_flow": 0.0,
		"dither_animate": 0.0,
		"dither_strength": 0.72,
		"dither_fauna": 1.0,
		"highlight_rolloff": 0.0,
		"outline_strength": 0.0,
		"outline_exterior": 0.0,
		"outline_haze": 0.0,
		"outline_color_mode": 0.0,
		"glow_outline": 1.0,
		"crt_mode": 0.0,
		"crt_curve": 0.0,
		"crt_strength": 0.0,
		"phosphor_bloom": 0.0,
		"display_bezel": 0.0,
		"display_mode": 0.0,
		"duotone_mode": "none",
		"pixel_anim_fps": 0.0,
		"caustic_pixel": 0.0,
		"caustic_step": 0.0,
		"sparkle_pixels": 0.0,
		"selective_glow_strength": 0.55,
		"depth_fog_bands": 0.75,
		"depth_fog_band_count": 6.0,
		"beam_posterize": 0.32,
		"hardscape_outline_strength": 0.0,
		"night_palette_scale": 1.0,
		"pp_vignette_strength": 0.24,
		"shader_perf_tier": 0,
	},
	"pocket": {
		"label": "Pocket",
		"w": 160, "h": 144,
		"duotone_mode": "handheld",
		"dither_pattern": 1,
		"display_mode": 1.0,
		"palette_limit": 4,
		"crt_mode": 0.0,
		"crt_curve": 0.0,
		"phosphor_bloom": 0.0,
	},
	"sixteen": {
		"label": "Sixteen-bit",
		"w": 320, "h": 180,
		"palette_limit": 32,
		"dither_pattern": 0,
		"outline_color_mode": 1.0,
		"outline_strength": 0.45,
		"display_mode": 0.0,
		"duotone_mode": "none",
	},
	"arcade": {
		"label": "Arcade",
		"w": 384, "h": 216,
		"palette_limit": 48,
		"crt_mode": 3.0,
		"crt_curve": 0.15,
		"phosphor_bloom": 0.35,
		"display_mode": 0.0,
		"duotone_mode": "none",
	},
	"mono": {
		"label": "Monochrome",
		"w": 512, "h": 288,
		"palette_limit": 2,
		"dither_pattern": 3,
		"display_mode": 2.0,
		"outline_strength": 0.0,
		"duotone_mode": "none",
	},
	"night_market": {
		"label": "Night market",
		"w": 320, "h": 180,
		"palette_limit": 48,
		"selective_glow_strength": 1.2,
		"crt_strength": 0.5,
		"crt_mode": 0.0,
		"night_palette_scale": 1.4,
		"display_mode": 0.0,
	},
	"diorama": {
		"label": "Diorama",
		"w": 640, "h": 360,
		"palette_limit": 48,
		"hardscape_outline_strength": 0.3,
		"pp_vignette_strength": 0.55,
		"dither_fauna": 0.0,
		"display_mode": 0.0,
		"crt_mode": 0.0,
	},
	"soft": {
		"label": "Soft pixel",
		"w": 480, "h": 270,
		"palette_limit": 48,
		"dither_strength": 0.3,
		"outline_strength": 0.0,
		"creature_outline_strength": 0.0,
		"upscale_mode": "sharp",
		"crt_mode": 0.0,
		"crt_curve": 0.0,
		"phosphor_bloom": 0.0,
		"display_mode": 0.0,
		"duotone_mode": "none",
	},
	"print": {
		"label": "Print",
		"w": 512, "h": 288,
		"palette_limit": 8,
		"dither_pattern": 7,
		"dither_strength": 0.85,
		"outline_strength": 0.0,
		"creature_outline_strength": 0.0,
		"paper_finish": true,
		"upscale_mode": "",
		"crt_mode": 0.0,
		"crt_curve": 0.0,
		"phosphor_bloom": 0.0,
		"display_mode": 0.0,
		"duotone_mode": "none",
	},
}

const BUNDLES: Dictionary = {
	"storybook": {"film_stock": "ghibli", "label": "Storybook"},
}

const WOODBLOCK_INKS: Array[Color] = [
	Color(0.08, 0.10, 0.28),
	Color(0.05, 0.16, 0.38),
	Color(0.72, 0.16, 0.12),
	Color(0.72, 0.48, 0.18),
	Color(0.22, 0.42, 0.18),
	Color(0.45, 0.44, 0.42),
	Color(0.78, 0.45, 0.48),
	Color(0.08, 0.07, 0.06),
]

const LOOKS: Dictionary = {
	"pixel": {
		"label": "Pixel",
		"description": "Palette-quantized pixel art. The default look.",
		"pass_shader": "res://shaders/palette_quantize.gdshader",
		"pass_shader_potato": "res://shaders/palette_quantize_potato.gdshader",
		"finish_shader": "",
		"filter": "nearest",
		"palette_policy": "locked",
		"min_internal": Vector2i(256, 144),
		"uses_pigment_field": false,
		"uses_finish_pass": false,
		"supports_potato": true,
		"flatten": 0.0,
		"cost": "light",
		"params": [],
	},
	"watercolor": {
		"label": "Watercolor",
		"description": "Pigment on paper. Colour in the water follows the current.",
		"pass_shader": "res://shaders/look_watercolor.gdshader",
		"pass_shader_lite": "res://shaders/look_watercolor_lite.gdshader",
		"finish_shader": "res://shaders/look_watercolor_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": true,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 1.0,
		"cost": "heavy",
		"params": [
			{"key": "wash_radius", "label": "Wash", "min": 1.0, "max": 4.0, "default": 2.0, "step": 0.5},
			{"key": "pigment_load", "label": "Pigment", "min": 0.6, "max": 1.4, "default": 1.0, "step": 0.05},
			{"key": "wet_edge", "label": "Wet edge", "min": 0.0, "max": 1.5, "default": 0.65, "step": 0.05},
			{"key": "granulation", "label": "Granulation", "min": 0.0, "max": 0.6, "default": 0.18, "step": 0.01},
			{"key": "reserve_white", "label": "Reserved white", "min": 0.7, "max": 0.98, "default": 0.86, "step": 0.01},
			{"key": "paper_strength", "label": "Paper", "min": 0.0, "max": 0.2, "default": 0.06, "step": 0.01},
			{"key": "ink_line", "label": "Pencil line", "min": 0.0, "max": 1.0, "default": 0.25, "step": 0.05},
			{"key": "glaze_layers", "label": "Glazes", "min": 1.0, "max": 3.0, "default": 1.0, "step": 1.0},
			{"key": "spatter", "label": "Spatter", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
			{"key": "deckle", "label": "Deckle", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
			{"key": "paper_kind", "label": "Paper kind", "min": 0.0, "max": 3.0, "default": 1.0, "step": 1.0},
			{"key": "temperature_split", "label": "Temperature", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
			{"key": "max_chroma", "label": "Chroma cap", "min": 0.4, "max": 1.2, "default": 1.0, "step": 0.05},
			{"key": "night_bias", "label": "Night bias", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
		],
		"presets": {
			"loose": {
				"label": "Loose",
				"wash_radius": 3.0,
				"wet_edge": 1.2,
				"paper_kind": 2.0,
				"granulation": 0.28,
				"ink_line": 0.1,
				"night_bias": 0.0,
			},
			"botanical": {
				"label": "Botanical",
				"wash_radius": 1.5,
				"wet_edge": 0.35,
				"paper_kind": 0.0,
				"granulation": 0.08,
				"ink_line": 0.5,
				"night_bias": 0.0,
			},
			"nocturne": {
				"label": "Nocturne",
				"wash_radius": 2.0,
				"wet_edge": 0.5,
				"paper_kind": 1.0,
				"pigment_load": 1.15,
				"ink_line": 0.15,
				"night_bias": 1.0,
				"temperature_split": 0.35,
			},
		},
	},
	"ink": {
		"label": "Ink",
		"description": "Sumi ink on rice paper, with one vermilion accent. Fine type is harder to read.",
		"pass_shader": "res://shaders/look_ink.gdshader",
		"pass_shader_lite": "res://shaders/look_ink.gdshader",
		"finish_shader": "res://shaders/look_watercolor_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": true,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "light",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "paper_kind", "label": "Paper kind", "min": 0.0, "max": 3.0, "default": 3.0, "step": 1.0},
			{"key": "ink_night_invert", "label": "Night invert", "min": 0.0, "max": 1.0, "default": 1.0, "step": 1.0},
		],
	},
	"gouache": {
		"label": "Gouache",
		"description": "Flat opaque paint in a few values.",
		"pass_shader": "res://shaders/look_gouache.gdshader",
		"pass_shader_lite": "res://shaders/look_gouache.gdshader",
		"finish_shader": "res://shaders/look_gouache_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "light",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "gouache_steps", "label": "Steps", "min": 3.0, "max": 8.0, "default": 5.0, "step": 1.0},
			{"key": "edge_highlight", "label": "Edge light", "min": 0.0, "max": 2.0, "default": 1.0, "step": 0.05},
			{"key": "vignette_amt", "label": "Vignette", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
			{"key": "soft_edges", "label": "Soft edges", "min": 0.0, "max": 1.0, "default": 0.0, "step": 1.0},
			{"key": "deckle", "label": "Deckle", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
		],
		"presets": {
			"travel_poster": {
				"label": "Travel poster",
				"gouache_steps": 4.0,
				"edge_highlight": 1.6,
				"vignette_amt": 0.85,
				"soft_edges": 0.0,
				"deckle": 0.0,
			},
			"childrens_book": {
				"label": "Children's book",
				"gouache_steps": 6.0,
				"edge_highlight": 0.25,
				"vignette_amt": 0.15,
				"soft_edges": 1.0,
				"deckle": 0.7,
			},
		},
	},
	"woodblock": {
		"label": "Woodblock",
		"description": "Flat colour plates and a dark key line. Fine type is harder to read.",
		"pass_shader": "res://shaders/look_woodblock.gdshader",
		"pass_shader_lite": "res://shaders/look_woodblock.gdshader",
		"finish_shader": "res://shaders/look_woodblock_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "medium",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "paper_age", "label": "Aged paper", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
		],
	},
	"stained_glass": {
		"label": "Stained glass",
		"description": "Leaded cells of saturated colour. Fine type is harder to read.",
		"pass_shader": "res://shaders/look_stained_glass.gdshader",
		"pass_shader_lite": "res://shaders/look_stained_glass.gdshader",
		"finish_shader": "",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": false,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "medium",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "cell_size", "label": "Cell size", "min": 6.0, "max": 28.0, "default": 14.0, "step": 1.0},
			{"key": "rose_window", "label": "Rose window", "min": 0.0, "max": 1.0, "default": 0.0, "step": 1.0},
		],
	},
	"pastel": {
		"label": "Pastel",
		"description": "Chalk on toned paper.",
		"pass_shader": "res://shaders/look_pastel.gdshader",
		"pass_shader_lite": "res://shaders/look_pastel.gdshader",
		"finish_shader": "res://shaders/look_watercolor_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "light",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "paper_kind", "label": "Paper kind", "min": 0.0, "max": 3.0, "default": 2.0, "step": 1.0},
			{"key": "dust", "label": "Dust", "min": 0.0, "max": 1.0, "default": 0.6, "step": 0.05},
			{"key": "edge_sharp", "label": "Fixative", "min": 0.0, "max": 1.0, "default": 0.0, "step": 0.05},
		],
		"presets": {
			"fixative": {
				"label": "Fixative",
				"dust": 0.1,
				"edge_sharp": 1.0,
			},
		},
	},
	"storybook": {
		"label": "Storybook",
		"description": "Flat colour and a clean ink line.",
		"pass_shader": "res://shaders/look_storybook.gdshader",
		"pass_shader_lite": "res://shaders/look_storybook.gdshader",
		"finish_shader": "",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": false,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "light",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "line_boil", "label": "Line boil", "min": 0.0, "max": 1.0, "default": 0.0, "step": 1.0},
		],
	},
	"cyanotype": {
		"label": "Cyanotype",
		"description": "A blueprint of the tank. One hue, so fine type is harder to read.",
		"pass_shader": "res://shaders/look_cyanotype.gdshader",
		"pass_shader_lite": "res://shaders/look_cyanotype.gdshader",
		"finish_shader": "res://shaders/look_cyanotype_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": true,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "light",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "tone", "label": "Tone", "min": 0.0, "max": 2.0, "default": 0.0, "step": 1.0},
		],
	},
	"lantern": {
		"label": "Lantern",
		"description": "The tank lit from inside. At noon the room stays half as bright. A dark picture, so fine type is harder to read.",
		"pass_shader": "res://shaders/look_lantern.gdshader",
		"pass_shader_lite": "res://shaders/look_lantern.gdshader",
		"finish_shader": "",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": true,
		"uses_finish_pass": false,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "medium",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "lantern_frame", "label": "Paper frame", "min": 0.0, "max": 1.0, "default": 0.0, "step": 1.0},
		],
	},
	"oil": {
		"label": "Oil",
		"description": "Thick paint and a soft stroke.",
		"pass_shader": "res://shaders/look_oil.gdshader",
		"pass_shader_lite": "res://shaders/look_oil.gdshader",
		"finish_shader": "res://shaders/look_oil_finish.gdshader",
		"filter": "linear",
		"palette_policy": "free",
		"min_internal": Vector2i(512, 288),
		"uses_pigment_field": false,
		"uses_finish_pass": true,
		"supports_potato": true,
		"flatten": 0.6,
		"cost": "medium",
		"params": [
			{"key": "strength", "label": "Strength", "min": 0.0, "max": 1.0, "default": 0.85, "step": 0.05},
			{"key": "stroke_scale", "label": "Stroke", "min": 0.3, "max": 1.6, "default": 1.0, "step": 0.05},
			{"key": "chroma", "label": "Chroma", "min": 0.6, "max": 1.6, "default": 1.0, "step": 0.05},
			{"key": "broken", "label": "Broken colour", "min": 0.0, "max": 1.0, "default": 0.0, "step": 1.0},
		],
		"presets": {
			"impressionist": {
				"label": "Impressionist",
				"stroke_scale": 0.55,
				"chroma": 1.35,
				"broken": 1.0,
			},
		},
	},
}


static func apply_pixel_style(cfg: Node, style_id: String) -> void:
	if cfg == null:
		return
	var spec: Variant = PIXEL_STYLES.get(style_id, {})
	if not spec is Dictionary or (spec as Dictionary).is_empty():
		return
	var style: Dictionary = spec
	cfg.set("render_look", "pixel")
	cfg.set("render_width", int(style.get("w", cfg.get("render_width"))))
	cfg.set("render_height", int(style.get("h", cfg.get("render_height"))))
	for key in style.keys():
		var field: String = String(key)
		if field == "label" or field == "w" or field == "h":
			continue
		cfg.set(field, style[key])
	if not style.has("upscale_mode"):
		cfg.set("upscale_mode", "")
	if not style.has("paper_finish"):
		cfg.set("paper_finish", false)
	if PIXEL_STYLES.has(style_id):
		cfg.set("pixel_style", style_id)
	if not bool(cfg.get("capture_mode")) and cfg.has_method("save_to_disk"):
		cfg.save_to_disk()
	if cfg.has_method("notify_look_changed"):
		cfg.call("notify_look_changed", "pixel")


static func look_of_the_day() -> String:
	var now: Dictionary = Time.get_datetime_dict_from_system()
	var n: int = int(now.get("year", 0)) * 366 + int(now.get("month", 1)) * 31 + int(now.get("day", 1))
	var ids: Array = LOOKS.keys()
	if ids.is_empty():
		return "pixel"
	return String(ids[posmod(n, ids.size())])


static func random_choice(rng: RandomNumberGenerator) -> Dictionary:
	var ids: Array = LOOKS.keys()
	if ids.is_empty():
		return {"look": "pixel", "preset": ""}
	var id: String = String(ids[rng.randi_range(0, ids.size() - 1)])
	var preset: String = ""
	var presets: Variant = entry(id).get("presets", {})
	if presets is Dictionary and not (presets as Dictionary).is_empty():
		var keys: Array = (presets as Dictionary).keys()
		preset = String(keys[rng.randi_range(0, keys.size() - 1)])
	return {"look": id, "preset": preset}


static func resolve_id(id: String) -> String:
	var key := id
	if MIGRATIONS.has(key):
		key = String(MIGRATIONS[key])
	if LOOKS.has(key):
		return key
	return "pixel"


static func entry(id: String) -> Dictionary:
	return LOOKS[resolve_id(id)]


static func params_of(id: String) -> Array:
	var raw: Variant = entry(id).get("params", [])
	return raw if raw is Array else []


static func param_default(id: String, key: String) -> float:
	for spec_v in params_of(id):
		if spec_v is Dictionary and String((spec_v as Dictionary).get("key", "")) == key:
			return float((spec_v as Dictionary).get("default", 0.0))
	return 0.0


static func param_value(cfg: Node, id: String, key: String) -> float:
	var fallback := param_default(id, key)
	if cfg == null:
		return fallback
	var all: Variant = cfg.get("render_look_params")
	if not all is Dictionary:
		return fallback
	var bag: Variant = (all as Dictionary).get(resolve_id(id), {})
	if not bag is Dictionary:
		return fallback
	return float((bag as Dictionary).get(key, fallback))


static func has_param(id: String, key: String) -> bool:
	if resolve_id(id) == "pixel":
		return true
	if key in COMMON_UNIFORMS:
		return true
	for spec_v in params_of(id):
		if spec_v is Dictionary and String((spec_v as Dictionary).get("key", "")) == key:
			return true
	return false


static func palette_policy(id: String) -> String:
	return String(entry(id).get("palette_policy", "locked"))


static func filter_name(id: String) -> String:
	var name := String(entry(id).get("filter", "nearest"))
	return name if name == "linear" else "nearest"


static func filter_mode(id: String) -> int:
	# VISUAL_TRUTH #392 — only the pixel look blits nearest; painterly looks linear.
	if resolve_id(id) == "pixel":
		return CanvasItem.TEXTURE_FILTER_NEAREST
	return CanvasItem.TEXTURE_FILTER_LINEAR


static func min_internal_size(id: String) -> Vector2i:
	var v: Variant = entry(id).get("min_internal", Vector2i(256, 144))
	return v if v is Vector2i else Vector2i(256, 144)


static func uses_pigment_field(id: String) -> bool:
	return bool(entry(id).get("uses_pigment_field", false))


static func uses_finish_pass(id: String) -> bool:
	return bool(entry(id).get("uses_finish_pass", false)) and not String(entry(id).get("finish_shader", "")).is_empty()


static func pass_shader_path(id: String, tier: int) -> String:
	var e := entry(id)
	if tier >= 2 and bool(e.get("supports_potato", false)):
		var potato := String(e.get("pass_shader_potato", ""))
		if not potato.is_empty():
			return potato
		var lite := String(e.get("pass_shader_lite", ""))
		if not lite.is_empty():
			return lite
	if tier >= 1:
		var lite_path := String(e.get("pass_shader_lite", ""))
		if not lite_path.is_empty() and resolve_id(id) != "pixel":
			return lite_path
	var path := String(e.get("pass_shader", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return String(LOOKS["pixel"]["pass_shader"])
	return path


static func pass_shader_for(id: String, tier: int) -> Shader:
	var path := pass_shader_path(id, tier)
	var shader := load(path) as Shader
	if shader == null:
		shader = load(String(LOOKS["pixel"]["pass_shader"])) as Shader
	return shader


static func warm_passes() -> void:
	for id in LOOKS.keys():
		pass_shader_for(String(id), 0)
		pass_shader_for(String(id), 2)


static func finish_shader_for(id: String) -> Shader:
	if not uses_finish_pass(id):
		return null
	return load(String(entry(id).get("finish_shader", ""))) as Shader


# VISUAL_TRUTH_500 #405 — display finish combos that fight each other.
const _PAINTERLY_FINISH_LOOKS: Array[String] = [
	"watercolor", "ink", "gouache", "woodblock", "pastel", "cyanotype", "oil",
]


static func allows_finish(look_id: String, finish_id: String) -> bool:
	var resolved := resolve_id(look_id)
	if String(finish_id) == "crt":
		return not _PAINTERLY_FINISH_LOOKS.has(resolved)
	return true


static func apply_preset(cfg: Node, look_id: String, preset_id: String) -> void:
	if cfg == null:
		return
	var resolved := resolve_id(look_id)
	var presets: Variant = entry(resolved).get("presets", {})
	if not presets is Dictionary:
		return
	var spec: Variant = (presets as Dictionary).get(preset_id, {})
	if not spec is Dictionary:
		return
	var all: Dictionary = {}
	var existing: Variant = cfg.get("render_look_params")
	if existing is Dictionary:
		all = (existing as Dictionary).duplicate(true)
	var bag: Dictionary = {}
	var bag_v: Variant = all.get(resolved, {})
	if bag_v is Dictionary:
		bag = (bag_v as Dictionary).duplicate(true)
	for key in (spec as Dictionary).keys():
		if String(key) == "label":
			continue
		bag[String(key)] = float((spec as Dictionary)[key])
	all[resolved] = bag
	cfg.set("render_look_params", all)
	if not bool(cfg.get("capture_mode")) and cfg.has_method("save_to_disk"):
		cfg.save_to_disk()
	if cfg.has_method("notify_look_changed"):
		cfg.call("notify_look_changed", resolved)


static func apply_paired_stock(cfg: Node, id: String) -> void:
	if cfg == null or not cfg.has_method("apply_film_stock"):
		return
	var paired: Variant = BUNDLES.get(resolve_id(id), {})
	if not paired is Dictionary:
		return
	var stock: String = String((paired as Dictionary).get("film_stock", ""))
	if stock != "":
		cfg.call("apply_film_stock", stock)


static func apply(cfg: Node, id: String) -> void:
	if cfg == null:
		return
	var resolved := resolve_id(id)
	cfg.set("render_look", resolved)
	if not bool(cfg.get("capture_mode")) and cfg.has_method("save_to_disk"):
		cfg.save_to_disk()
	if cfg.has_method("notify_look_changed"):
		cfg.call("notify_look_changed", resolved)
