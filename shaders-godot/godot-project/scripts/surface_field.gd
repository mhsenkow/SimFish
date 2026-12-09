# VISUAL_TRUTH_500 #001 — analytic water-surface height + slope for shared shaders.
#
# Matches the four-term wave spectrum (and filter return wedge) in
# shaders/water.gdshader vertex stage, without the live flow / floater-point
# terms that still run only on the water mesh.
class_name SurfaceField
extends RefCounted

const GRID_W: int = 128
const GRID_H: int = 72

const WAVE_AMPLITUDE: float = 0.028
const WAVE2_AMPLITUDE: float = 0.012
const WAVE_SPEED: float = 0.85
const WAVE_SCALE: float = 0.42
const POND_WIND: float = 0.0
const POND_CALM: float = 0.0
const WAKE_AMP: float = 1.0

const FLOATER_DAMP_FLOOR: float = 0.18

var _half_w: float = 6.0
var _half_d: float = 3.0
var _img: Image = null
var _tex: ImageTexture = null
var _heights: PackedFloat32Array = PackedFloat32Array()


func _init(half_w: float = 6.0, half_d: float = 3.0) -> void:
	_half_w = maxf(half_w, 0.5)
	_half_d = maxf(half_d, 0.5)
	_heights.resize(GRID_W * GRID_H)
	_img = Image.create(GRID_W, GRID_H, false, Image.FORMAT_RGBAF)
	_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_tex = ImageTexture.create_from_image(_img)


func texture() -> ImageTexture:
	return _tex


func pixels() -> Image:
	return _img


func sample_slope(uv: Vector2) -> Vector2:
	if _img == null:
		return Vector2.ZERO
	var u: float = clampf(uv.x, 0.0, 1.0)
	var v: float = clampf(uv.y, 0.0, 1.0)
	var fx: float = u * float(GRID_W - 1)
	var fy: float = v * float(GRID_H - 1)
	var x0: int = int(floor(fx))
	var y0: int = int(floor(fy))
	var x1: int = mini(x0 + 1, GRID_W - 1)
	var y1: int = mini(y0 + 1, GRID_H - 1)
	var tx: float = fx - float(x0)
	var ty: float = fy - float(y0)
	var c00: Color = _img.get_pixel(x0, y0)
	var c10: Color = _img.get_pixel(x1, y0)
	var c01: Color = _img.get_pixel(x0, y1)
	var c11: Color = _img.get_pixel(x1, y1)
	var top: Color = c00.lerp(c10, tx)
	var bot: Color = c01.lerp(c11, tx)
	var c: Color = top.lerp(bot, ty)
	return Vector2(c.r, c.g)


func step(time_s: float, outflow_uv: Vector2, outflow_strength: float,
		floater_cover: float) -> void:
	if _img == null:
		return
	var cover: float = clampf(floater_cover, 0.0, 1.0)
	var amp_scale: float = lerpf(1.0, FLOATER_DAMP_FLOOR, cover)
	var damp_a: float = amp_scale
	for j in GRID_H:
		var vz: float = lerpf(-_half_d, _half_d, float(j) / float(GRID_H - 1))
		for i in GRID_W:
			var ux: float = lerpf(-_half_w, _half_w, float(i) / float(GRID_W - 1))
			var h: float = _wave_height(ux, vz, time_s, outflow_uv, outflow_strength,
				amp_scale)
			_heights[i + GRID_W * j] = h
	var dx: float = (_half_w * 2.0) / float(GRID_W - 1)
	var dz: float = (_half_d * 2.0) / float(GRID_H - 1)
	for j in GRID_H:
		for i in GRID_W:
			var idx: int = i + GRID_W * j
			var im: int = clampi(i - 1, 0, GRID_W - 1)
			var ip: int = clampi(i + 1, 0, GRID_W - 1)
			var jm: int = clampi(j - 1, 0, GRID_H - 1)
			var jp: int = clampi(j + 1, 0, GRID_H - 1)
			var dhdx: float = (_heights[ip + GRID_W * j] - _heights[im + GRID_W * j]) \
				/ (float(ip - im) * dx)
			var dhdz: float = (_heights[i + GRID_W * jp] - _heights[i + GRID_W * jm]) \
				/ (float(jp - jm) * dz)
			_img.set_pixel(i, j, Color(dhdx, dhdz, _heights[idx], damp_a))
	_tex.set_image(_img)


func _wave_height(x: float, z: float, time_s: float, outflow_uv: Vector2,
		outflow_strength: float, amp_scale: float) -> float:
	var ws: float = WAVE_SCALE
	var spd: float = WAVE_SPEED
	var t: float = time_s
	var w1: float = sin(x * ws + t * spd) * cos(z * ws * 0.91 - t * spd * 0.74)
	var w2: float = sin(x * ws * 1.55 - t * spd * 1.05) \
		* sin(z * ws * 1.35 + t * spd * 0.88)
	var w3: float = sin(x * ws * 3.2 + t * spd * 2.1) \
		* cos(z * ws * 2.8 - t * spd * 1.9)
	var wind_w: float = sin(x * ws * 0.55 + t * spd * 0.35 + z * 0.08) \
		* cos(z * ws * 0.48 - t * spd * 0.28)
	var wind_mod: float = clampf(
		0.35 + 0.65 * sin(x * 0.16 + t * 0.07) * cos(z * 0.13 - t * 0.05),
		0.0, 1.0)
	var calm_waves: float = lerpf(1.0, 0.12, POND_CALM)
	var h: float = (WAVE_AMPLITUDE * (w1 * 0.52 + w2 * 0.33)
		+ WAVE2_AMPLITUDE * w3
		+ POND_WIND * WAVE_AMPLITUDE * 0.35 * wind_w * wind_mod) \
		* calm_waves * WAKE_AMP * amp_scale
	if outflow_strength > 0.0001:
		var od: Vector2 = Vector2(x, z) - outflow_uv
		var near_out: float = exp(-od.dot(od) * 1.8) * outflow_strength
		h += (WAVE_AMPLITUDE * 1.4
			+ sin(t * spd * 3.0 + x * 4.0) * 0.012) * near_out
	return h