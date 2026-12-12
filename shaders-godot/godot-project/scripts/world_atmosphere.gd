# Unified atmosphere: day/night curves, water-column murk, caustic/god-ray
# attenuation, sim clock, shape-aware mineral spots, aeration substrate flow.
class_name WorldAtmosphere
extends RefCounted

const DEFAULTS: Dictionary = {
	"room_warmth": 0.52,
	"sunset_boost": 1.0,
	"night_depth_boost": 1.0,
	"ice_lens_strength": 0.0,
	"tannin_affinity": 0.0,
	"sim_clock": true,
}

# BEAUTY_2000 #0601. Clean-water bundles. Chemistry still layers on top.
const WATER_PRESETS: Dictionary = {
	"crystal": {
		"label": "Crystal", "swatch": Color(0.62, 0.84, 0.90),
		"shallow_color": Color(0.68, 0.88, 0.92), "deep_color": Color(0.18, 0.46, 0.62),
		"tint_strength": 0.04, "depth_absorption": 0.16, "aerial_haze": 0.10,
		"turbidity_haze": 0.02, "tannin_depth_ramp": 0.0,
	},
	"tea": {
		"label": "Tea", "swatch": Color(0.72, 0.48, 0.22),
		"shallow_color": Color(0.72, 0.48, 0.22), "deep_color": Color(0.28, 0.12, 0.06),
		"tint_strength": 0.28, "depth_absorption": 0.48, "aerial_haze": 0.30,
		"turbidity_haze": 0.12, "tannin_depth_ramp": 0.45,
	},
	"emerald": {
		"label": "Emerald", "swatch": Color(0.28, 0.62, 0.48),
		"shallow_color": Color(0.28, 0.62, 0.48), "deep_color": Color(0.05, 0.24, 0.18),
		"tint_strength": 0.18, "depth_absorption": 0.40, "aerial_haze": 0.26,
		"turbidity_haze": 0.10, "tannin_depth_ramp": 0.08,
	},
	"jade_milk": {
		"label": "Jade milk", "swatch": Color(0.70, 0.78, 0.62),
		"shallow_color": Color(0.70, 0.78, 0.62), "deep_color": Color(0.42, 0.55, 0.40),
		"tint_strength": 0.22, "depth_absorption": 0.36, "aerial_haze": 0.42,
		"turbidity_haze": 0.34, "tannin_depth_ramp": 0.05,
	},
	"moonpool": {
		"label": "Moonpool", "swatch": Color(0.45, 0.55, 0.72),
		"shallow_color": Color(0.45, 0.55, 0.72), "deep_color": Color(0.08, 0.12, 0.32),
		"tint_strength": 0.12, "depth_absorption": 0.44, "aerial_haze": 0.28,
		"turbidity_haze": 0.06, "tannin_depth_ramp": 0.0,
	},
	"spring": {
		"label": "Spring", "swatch": Color(0.62, 0.84, 0.78),
		"shallow_color": Color(0.62, 0.84, 0.78), "deep_color": Color(0.35, 0.62, 0.58),
		"tint_strength": 0.06, "depth_absorption": 0.12, "aerial_haze": 0.14,
		"turbidity_haze": 0.03, "tannin_depth_ramp": 0.0,
	},
	"peat": {
		"label": "Peat", "swatch": Color(0.55, 0.32, 0.14),
		"shallow_color": Color(0.55, 0.32, 0.14), "deep_color": Color(0.22, 0.08, 0.05),
		"tint_strength": 0.42, "depth_absorption": 0.70, "aerial_haze": 0.36,
		"turbidity_haze": 0.16, "tannin_depth_ramp": 0.85,
	},
	"lagoon": {
		"label": "Lagoon", "swatch": Color(0.35, 0.78, 0.74),
		"shallow_color": Color(0.35, 0.78, 0.74), "deep_color": Color(0.08, 0.22, 0.55),
		"tint_strength": 0.10, "depth_absorption": 0.26, "aerial_haze": 0.10,
		"turbidity_haze": 0.02, "tannin_depth_ramp": 0.0,
	},
	"glacier": {
		"label": "Glacier", "swatch": Color(0.72, 0.86, 0.90),
		"shallow_color": Color(0.72, 0.86, 0.90), "deep_color": Color(0.45, 0.68, 0.78),
		"tint_strength": 0.08, "depth_absorption": 0.18, "aerial_haze": 0.55,
		"turbidity_haze": 0.08, "tannin_depth_ramp": 0.0,
	},
}


static func atmosphere_profile(cfg: Node) -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate()
	if cfg == null or not cfg.has_method("current_environment_profile"):
		return out
	var prof: Dictionary = cfg.current_environment_profile()
	for key in DEFAULTS.keys():
		if prof.has(key):
			out[key] = prof[key]
	# HOLISTIC #048 — blackwater biotope floors tannin affinity even when the
	# room profile is shy, so healthy tea water is not "low clarity" murk.
	var Aesthetics := preload("res://scripts/aesthetics_runtime.gd")
	var bw: Dictionary = Aesthetics.blackwater_contrast_bundle(
		Aesthetics.biotope_palette_key(cfg))
	if not bw.is_empty():
		var floor_t: float = float(bw.get("tannin_affinity_min", 0.0))
		out["tannin_affinity"] = maxf(float(out.get("tannin_affinity", 0.0)), floor_t)
	return out


# Winter is cool and short, summer is warm and long. A negative hemisphere
# flips the calendar. A pin ("winter", "spring", "summer", "autumn") holds it.
static func season_name(month: int, hemisphere: int, pin: String) -> String:
	var held: String = pin.to_lower()
	if held in ["winter", "spring", "summer", "autumn"]:
		return held
	var shifted: int = month
	if hemisphere < 0:
		shifted = ((month - 1 + 6) % 12) + 1
	if shifted == 12 or shifted <= 2:
		return "winter"
	if shifted <= 5:
		return "spring"
	if shifted <= 8:
		return "summer"
	return "autumn"


const SEASON_PALETTE_HUE: Dictionary = {
	"winter": -0.06,
	"spring": 0.045,
	"summer": 0.07,
	"autumn": 0.03,
}


static func palette_hue(season: String) -> float:
	return float(SEASON_PALETTE_HUE.get(season, 0.03))


static func shadow_stretch(phase: float) -> float:
	var from_noon: float = absf(fposmod(phase, 1.0) - 0.25)
	return clampf(from_noon / 0.28, 0.0, 1.0)


static func seasonal_light(month: int, hemisphere: int, pin: String) -> Dictionary:
	match season_name(month, hemisphere, pin):
		"winter":
			return {"name": "winter", "hue": -0.07, "energy": 0.9, "day": 0.84, "haze": 0.0,
				"tree": Color(0.72, 0.78, 0.74)}
		"spring":
			return {"name": "spring", "hue": 0.05, "energy": 0.98, "day": 1.0, "haze": 0.02,
				"tree": Color(0.62, 0.95, 0.48)}
		"summer":
			return {"name": "summer", "hue": 0.08, "energy": 1.06, "day": 1.16, "haze": 0.07,
				"tree": Color(0.42, 0.72, 0.32)}
		_:
			return {"name": "autumn", "hue": 0.03, "energy": 0.95, "day": 0.94, "haze": 0.03,
				"tree": Color(0.78, 0.48, 0.22)}


static func moon_phase(unix: float = -1.0) -> float:
	var day: float = Time.get_unix_time_from_system() / 86400.0 if unix < 0.0 else unix / 86400.0
	return fposmod(day / 29.53, 1.0)


static func moon_illumination(phase: float, calendar_on: bool) -> float:
	var full: float = 1.0 - absf(phase - 0.5) * 2.0
	var base: float = 0.18 + 0.82 * clampf(full, 0.0, 1.0)
	if not calendar_on:
		return 0.55
	if phase < 0.08 or phase > 0.92:
		return base * 0.4
	if absf(phase - 0.5) < 0.08:
		return minf(1.35, base * 1.35)
	return base


static func is_full_moon(phase: float) -> bool:
	return absf(phase - 0.5) < 0.08


static func is_new_moon(phase: float) -> bool:
	return phase < 0.08 or phase > 0.92


static func solstice_note(month: int, day: int) -> String:
	if month == 6 and day == 21:
		return "The longest light of the year."
	if month == 12 and day == 21:
		return "The shortest light of the year."
	return ""


static func spring_bloom_week(season: String, day: int) -> bool:
	return season == "spring" and day >= 1 and day <= 7


static func keeper_birthday(month: int, day: int, spec: String) -> bool:
	var parts: PackedStringArray = spec.split("-", false)
	if parts.size() != 2:
		return false
	return int(parts[0]) == month and int(parts[1]) == day


static func seasonal_light_for(cfg: Node) -> Dictionary:
	var month: int = int(Time.get_datetime_dict_from_system().get("month", 6))
	var hemisphere: int = 1
	var pin: String = ""
	if cfg != null:
		hemisphere = int(cfg.get("season_hemisphere"))
		if hemisphere == 0:
			hemisphere = 1
		pin = String(cfg.get("season_pin"))
	return seasonal_light(month, hemisphere, pin)


# How much of the day the amber dusk occupies. At least an eighth of the cycle.
static func golden_span() -> float:
	return 0.16


# Named lights. Dawn is rose and low, day is neutral and high, dusk is amber,
# blue hour is a short cool gap, night is blue. A planted tank can dim at midday.
static func day_keyframe(phase: float, siesta: bool = false) -> Dictionary:
	var p: float = fposmod(phase, 1.0)
	var stops: Array = [
		[0.00, "night", Color(0.28, 0.36, 0.62), 0.10],
		[0.08, "dawn", Color(1.0, 0.55, 0.48), 0.34],
		[0.20, "day", Color(0.96, 0.97, 0.94), 1.0],
		[0.42, "day", Color(0.96, 0.97, 0.94), 1.0],
		[0.50, "dusk", Color(1.0, 0.58, 0.26), 0.42],
		[0.58, "dusk", Color(0.95, 0.52, 0.28), 0.36],
		[0.64, "blue", Color(0.48, 0.62, 0.95), 0.22],
		[0.74, "night", Color(0.28, 0.36, 0.62), 0.10],
		[1.00, "night", Color(0.28, 0.36, 0.62), 0.10],
	]
	var i: int = 0
	while i < stops.size() - 1 and p > float(stops[i + 1][0]):
		i += 1
	var a: Array = stops[i]
	var b: Array = stops[mini(i + 1, stops.size() - 1)]
	var span: float = maxf(float(b[0]) - float(a[0]), 0.0001)
	var t: float = clampf((p - float(a[0])) / span, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var energy: float = lerpf(float(a[3]), float(b[3]), t)
	if siesta and p > 0.28 and p < 0.38:
		energy *= 0.78
	var period: String = String(a[1]) if t < 0.5 else String(b[1])
	return {
		"period": period,
		"color": (a[2] as Color).lerp(b[2] as Color, t),
		"energy": energy,
	}


# Shared day/night lighting curves for room sky, tank fixture, and water tint.
static func day_night_lighting(sim_n: Node, cfg: Node) -> Dictionary:
	var dl: float = 1.0
	var dp: float = 0.25
	if sim_n != null:
		dl = float(sim_n.daylight())
		dp = fposmod(float(sim_n.day_phase), 1.0)
		if sim_n.get("day_phase_preview") != null and float(sim_n.day_phase_preview) >= 0.0:
			dp = fposmod(float(sim_n.day_phase_preview), 1.0)
	var sunset_hour: float = clampf(1.0 - absf(dp - 0.5) / 0.12, 0.0, 1.0)
	var dawn_glow: float = 0.0
	if dp < 0.12:
		dawn_glow = 1.0 - dp / 0.12
	elif dp > 0.92:
		dawn_glow = (dp - 0.92) / 0.08
	sunset_hour = maxf(sunset_hour, dawn_glow * 0.5)
	var deep_night: float = 1.0 - smoothstep(0.04, 0.58, dl)
	var tank_lights_on: bool = true
	var atm: Dictionary = atmosphere_profile(cfg)
	sunset_hour = minf(1.5, sunset_hour * float(atm["sunset_boost"]))
	const SUNSET_SHADER_CAP: float = 1.5
	sunset_hour = minf(SUNSET_SHADER_CAP, sunset_hour)
	deep_night = clampf(deep_night * float(atm["night_depth_boost"]), 0.0, 1.0)
	if cfg != null:
		tank_lights_on = not not cfg.tank_lights_on
	var planted: bool = cfg != null and String(cfg.get("lighting_preset")) == "planted"
	var key: Dictionary = day_keyframe(dp, planted)
	var season: Dictionary = seasonal_light_for(cfg)
	return {
		"dl": dl,
		"dp": dp,
		"sunset_hour": sunset_hour,
		"deep_night": deep_night,
		"tank_lights_on": tank_lights_on,
		"atmosphere": atm,
		"key_color": key["color"],
		"key_energy": key["energy"],
		"period": key["period"],
		"season_haze": float(season.get("haze", 0.0)),
		"season_energy": float(season.get("energy", 1.0)),
		"season_name": String(season.get("name", "summer")),
	}


static func bacterial_bloom_from_chemistry(water_chemistry) -> float:
	if water_chemistry == null:
		return 0.0
	var nh3: float = float(water_chemistry.ammonia)
	var no2: float = float(water_chemistry.nitrite)
	return clampf(((nh3 + no2 * 0.5) - 0.4) / 0.8, 0.0, 1.0)


# Water tint + transmittance bundle - ties the water shader to the same murk
# model plants use via WorldWaterVisuals.light_penetration().
static func water_column_bundle(tannins: float, bloom: float, floater_coverage: float,
		water_chemistry, shallow_rgb: Color, deep_rgb: Color,
		tannin_affinity: float = 0.0) -> Dictionary:
	var eff_tannins: float = clampf(tannins + tannin_affinity, 0.0, 0.65)
	var tannin_color := Color(0.83, 0.55, 0.25)
	var base_water := Color(shallow_rgb.r, shallow_rgb.g, shallow_rgb.b)
	var tinted: Color = base_water.lerp(tannin_color, eff_tannins * 0.80)
	if bloom > 0.01:
		var algae_green := Color(0.36, 0.62, 0.32)
		tinted = tinted.lerp(algae_green, bloom * 0.65)
	var tint_strength: float = eff_tannins * 0.88 + bloom * 0.62
	var shallow_a: float = 0.12 + eff_tannins * 0.12 + bloom * 0.14
	var deep_a: float = 0.20 + eff_tannins * 0.18 + bloom * 0.22
	var bact_bloom: float = bacterial_bloom_from_chemistry(water_chemistry)
	var transmittance: float = WorldWaterVisuals.light_penetration(
		floater_coverage, floater_coverage, bloom, eff_tannins)
	# Milky cycle haze stacks on top of green-water murk.
	transmittance *= 1.0 - bact_bloom * 0.38
	transmittance = clampf(transmittance, 0.06, 1.0)
	return {
		"tint_color": tinted,
		"tint_strength": clampf(tint_strength, 0.0, 0.85),
		"bloom_haze": bloom,
		"bacterial_bloom": bact_bloom,
		"shallow_color": Color(shallow_rgb.r, shallow_rgb.g, shallow_rgb.b, shallow_a),
		"deep_color": Color(deep_rgb.r, deep_rgb.g, deep_rgb.b, deep_a),
		"depth_fog": 0.42 + bloom * 0.12 + (1.0 - transmittance) * 0.22,
		"transmittance": transmittance,
	}


static func water_day_night_uniforms(ln: Dictionary) -> Dictionary:
	var dl: float = ln["dl"]
	var dp: float = ln["dp"]
	var sunset_hour: float = ln["sunset_hour"]
	var deep_night: float = ln["deep_night"]
	var tank_lights_on: bool = ln["tank_lights_on"]
	var sunset: float = sunset_hour * clampf(1.0 - deep_night * 0.35, 0.0, 1.0)
	var moon: float = clampf((0.22 - dl) / 0.22, 0.0, 1.0) * deep_night
	if tank_lights_on:
		moon *= 1.0 - deep_night * 0.92
	return {
		"sunset_warmth": sunset,
		"moonlight": moon,
		"day_phase_offset": dp,
	}


static func ice_lens_uniform(ln: Dictionary, atm: Dictionary) -> float:
	var dl: float = ln["dl"]
	var strength: float = float(atm.get("ice_lens_strength", 0.0))
	if strength <= 0.001:
		return 0.0
	return clampf((0.4 - dl) * strength, 0.0, 0.35)


static func modulate_caustic_intensity(base: float, transmittance: float,
		bact_bloom: float) -> float:
	var murk: float = clampf(1.0 - transmittance, 0.0, 1.0)
	var cycle_haze: float = bact_bloom * 0.45
	return base * clampf(transmittance * 0.70 + 0.30 - murk * 0.25 - cycle_haze, 0.04, 1.0)


static func modulate_god_ray_alpha(base_alpha: float, transmittance: float) -> float:
	return base_alpha * clampf(transmittance * 0.72 + 0.22, 0.06, 1.0)


static func apply_water_shader(mat: ShaderMaterial, column: Dictionary,
		day_night: Dictionary, ice_lens: float) -> void:
	if mat == null:
		return
	mat.set_shader_parameter("tint_color", column["tint_color"])
	mat.set_shader_parameter("tint_strength", column["tint_strength"])
	mat.set_shader_parameter("bloom_haze", column["bloom_haze"])
	mat.set_shader_parameter("bacterial_bloom", column["bacterial_bloom"])
	mat.set_shader_parameter("shallow_color", column["shallow_color"])
	mat.set_shader_parameter("deep_color", column["deep_color"])
	mat.set_shader_parameter("depth_fog", column["depth_fog"])
	var trans: float = float(column.get("transmittance", 1.0))
	mat.set_shader_parameter("depth_absorption",
		clampf(0.34 + (1.0 - trans) * 0.36, 0.0, 1.0))
	# macOS-safe atmospheric depth (#20) - volumetric fog stays off on Metal.
	# Floor slightly lower so near subjects keep punch; murk still ramps haze
	# at the back glass (HOLISTIC #041).
	var dn: Dictionary = water_day_night_uniforms(day_night)
	mat.set_shader_parameter("aerial_haze",
		clampf((0.34 + (1.0 - trans) * 0.40) * (1.0 + float(dn["sunset_warmth"]) * 0.35), 0.0, 0.78))
	mat.set_shader_parameter("surface_reflection",
		clampf(0.24 + float(dn["sunset_warmth"]) * 0.20, 0.0, 0.48))
	# HOLISTIC #047 — luminous surface without a dominant white canopy sheet.
	mat.set_shader_parameter("underside_mirror", 0.32)
	# Reflection roughness/art direction is independent of source power.
	# water.gdshader multiplies these gains by the same continuous sun,
	# fixture and moon energies that illuminate the solid surfaces.
	# A murky tank spreads the reflection instead of mirroring it.
	mat.set_shader_parameter("surface_spec_gain", 1.22 * clampf(trans, 0.0, 1.0))
	# A broad filtered lobe follows the ripples without pinprick aliasing at
	# low internal resolutions. This changes no render passes or texture reads.
	mat.set_shader_parameter("surface_spec_power", 64.0)
	mat.set_shader_parameter("under_glow", 1.0)
	mat.set_shader_parameter("turbidity_haze", clampf((1.0 - trans) * 0.85
		+ float(day_night.get("season_haze", 0.0)), 0.0, 0.72))
	mat.set_shader_parameter("flow_distortion", 0.38)
	mat.set_shader_parameter("floor_bounce", clampf(0.22 + float(dn["sunset_warmth"]) * 0.18, 0.0, 0.55))
	# Screen-space refraction removed — see the header of water.gdshader
	# (VISUAL_DIRECTIONS #12). The gate that used to live here tested for the
	# forward_plus renderer, which project.godot never selects, so the branch
	# was unreachable in every shipped build.
	var room_warm: float = float(dn["sunset_warmth"])
	mat.set_shader_parameter("room_sky_color", Vector3(
		lerp(0.48, 0.78, room_warm),
		lerp(0.52, 0.66, room_warm),
		lerp(0.62, 0.52, room_warm)))
	mat.set_shader_parameter("sunset_warmth", dn["sunset_warmth"])
	mat.set_shader_parameter("moonlight", dn["moonlight"])
	mat.set_shader_parameter("day_phase_offset", dn["day_phase_offset"])
	# Always clear a previous cold preset when the tank warms again.
	mat.set_shader_parameter("ice_lens", clampf(ice_lens, 0.0, 1.0))


static func surface_wave_speed(lights_on: bool, deep_night: float) -> float:
	var speed := 0.85
	if not lights_on and deep_night > 0.55:
		speed *= 0.7
	return speed


static func water_for_scenario(preset_id: String) -> String:
	var id: String = preset_id.to_lower()
	if id.contains("black") or id.contains("peat") or id.contains("tannin") \
			or id.contains("apisto") or id.contains("discus"):
		return "peat"
	if id.contains("reef") or id.contains("lagoon") or id.contains("salt") \
			or id.contains("marine") or id.contains("clownfish"):
		return "lagoon"
	if id.contains("hill") or id.contains("creek") or id.contains("stream") \
			or id.contains("glacier") or id.contains("rapid") or id.contains("river"):
		return "glacier"
	if id.contains("lake") or id.contains("rift") or id.contains("monolith") \
			or id.contains("goldfish") or id.contains("marimo") or id.contains("crystal"):
		return "crystal"
	if id.contains("iwagumi") or id.contains("stone") or id.contains("meadow") \
			or id.contains("palace") or id.contains("sorority") or id.contains("moss_cube"):
		return "spring"
	if id.contains("moon") or id.contains("twilight") or id.contains("jelly") \
			or id.contains("ruins"):
		return "moonpool"
	if id.contains("tea") or id.contains("amazon") or id.contains("oscar") \
			or id.contains("kuhli") or id.contains("ram") or id.contains("hatchet") \
			or id.contains("brackish"):
		return "tea"
	return "emerald"


static func water_preset(cfg: Node) -> Dictionary:
	if cfg == null:
		return {}
	var id := str(cfg.get("water_preset"))
	if id == "custom":
		var shallow: Color = cfg.get("water_shallow")
		var deep: Color = cfg.get("water_deep")
		return {
			"label": "Custom",
			"swatch": shallow,
			"shallow_color": shallow,
			"deep_color": deep,
			"tint_strength": 0.12,
			"depth_absorption": 0.28,
			"aerial_haze": 0.18,
			"turbidity_haze": 0.06,
			"tannin_depth_ramp": 0.0,
		}
	if id.is_empty() or not WATER_PRESETS.has(id):
		return {}
	return WATER_PRESETS[id]


static func clean_water_colors(cfg: Node, shallow: Color, deep: Color) -> Array:
	var preset := water_preset(cfg)
	if preset.is_empty():
		return [shallow, deep]
	return [preset["shallow_color"], preset["deep_color"]]


static func apply_water_preset_bias(mat: ShaderMaterial, cfg: Node, column: Dictionary) -> void:
	var preset := water_preset(cfg)
	if preset.is_empty() or mat == null:
		return
	var chem := clampf(float(column.get("tint_strength", 0.0)), 0.0, 1.0)
	mat.set_shader_parameter("tint_strength", lerpf(float(preset["tint_strength"]), float(mat.get_shader_parameter("tint_strength")), chem))
	mat.set_shader_parameter("depth_absorption", lerpf(float(preset["depth_absorption"]), float(mat.get_shader_parameter("depth_absorption")), chem))
	mat.set_shader_parameter("aerial_haze", lerpf(float(preset["aerial_haze"]), float(mat.get_shader_parameter("aerial_haze")), chem))
	mat.set_shader_parameter("turbidity_haze", lerpf(float(preset["turbidity_haze"]), float(mat.get_shader_parameter("turbidity_haze")), chem))
	mat.set_shader_parameter("tannin_depth_ramp", float(preset["tannin_depth_ramp"]) * (0.25 + chem))


static func apply_tank_depth_bias(mat: ShaderMaterial, cfg: Node) -> void:
	if mat == null or cfg == null:
		return
	var id := str(cfg.get("tank_preset"))
	var absorb := float(mat.get_shader_parameter("depth_absorption"))
	if id == "column_blackwater" or id == "round_column" \
			or id == "angelfish_pillar" or id == "jelly_cylinder":
		mat.set_shader_parameter("depth_absorption", clampf(absorb * 1.32, 0.0, 1.0))
	if id == "breeder_shallow" or id == "hillstream_rapid":
		mat.set_shader_parameter("depth_absorption", minf(absorb, 0.22))


# Room clock: sim day-phase by default; wall time when preset sets sim_clock false.
static func clock_hand_rotations(cfg: Node, sim: Node) -> Dictionary:
	var atm: Dictionary = atmosphere_profile(cfg)
	if bool(atm.get("sim_clock", true)) and sim != null:
		var dp: float = fposmod(float(sim.day_phase), 1.0)
		var hours: float = dp * 24.0
		var hr: float = fmod(hours, 12.0)
		var mn: float = fmod(hours * 60.0, 60.0)
		var sc: float = fmod(hours * 3600.0, 60.0)
		return {
			"hour_z": -((hr) + mn / 60.0 + sc / 3600.0) * (TAU / 12.0),
			"min_z": -(mn + sc / 60.0) * (TAU / 60.0),
		}
	var sys_time := Time.get_time_dict_from_system()
	var hr_w: float = float(sys_time.hour)
	var mn_w: float = float(sys_time.minute)
	var sc_w: float = float(sys_time.second)
	return {
		"hour_z": -((int(hr_w) % 12) + mn_w / 60.0 + sc_w / 3600.0) * (TAU / 12.0),
		"min_z": -(mn_w + sc_w / 60.0) * (TAU / 60.0),
	}


# Shape-aware mineral spot on interior glass near the meniscus.
static func pick_glass_mineral_position(fp: TankFootprint, water_y: float,
		tank_half_w: float, tank_half_d: float, rng: RandomNumberGenerator) -> Vector3:
	var y: float = water_y - rng.randf_range(0.04, 0.40)
	var inset: float = 0.04
	match fp.shape:
		"cylinder", "sphere":
			var ang: float = rng.randf() * TAU
			var rad: float = fp.radius_at_height(y, inset)
			return Vector3(cos(ang) * (rad - inset), y, sin(ang) * (rad - inset))
		"hex", "triangle":
			var corners: Array[Vector3] = fp.footprint_corners(24)
			if corners.is_empty():
				return Vector3.ZERO
			var i0: int = rng.randi() % corners.size()
			var i1: int = (i0 + 1) % corners.size()
			var edge: Vector3 = (corners[i0] as Vector3).lerp(corners[i1] as Vector3,
				rng.randf_range(0.12, 0.88))
			return Vector3(edge.x * 0.98, y, edge.z * 0.98)
		_:
			var wall_pick: int = rng.randi() % 4
			var x: float = 0.0
			var z: float = 0.0
			match wall_pick:
				0:
					x = rng.randf_range(-tank_half_w + 0.5, tank_half_w - 0.5)
					z = -tank_half_d + inset
				1:
					x = rng.randf_range(-tank_half_w + 0.5, tank_half_w - 0.5)
					z = tank_half_d - inset
				2:
					x = -tank_half_w + inset
					z = rng.randf_range(-tank_half_d + 0.5, tank_half_d - 0.5)
				_:
					x = tank_half_w - inset
					z = rng.randf_range(-tank_half_d + 0.5, tank_half_d - 0.5)
			return Vector3(x, y, z)


# Substrate ripple direction/strength from aeration anchor to jet (surface pop / spout).
static func substrate_flow_from_jet(origin: Vector3, jet: Vector3,
		flow_rate: float) -> Dictionary:
	var dx: float = jet.x - origin.x
	var dz: float = jet.z - origin.z
	var dir := Vector2(dx, dz)
	if dir.length_squared() < 1e-4:
		dir = Vector2(0.0, 1.0)
	else:
		dir = dir.normalized()
	var strength: float = clampf(0.10 + flow_rate * 0.14, 0.08, 0.42)
	return {"dir": dir, "strength": strength}
