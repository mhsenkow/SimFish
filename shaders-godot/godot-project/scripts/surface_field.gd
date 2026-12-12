# VISUAL_TRUTH_500 #001 — analytic water-surface height + slope for shared shaders.
#
# Matches the four-term wave spectrum (and filter return wedge) in
# shaders/water.gdshader vertex stage, without the live flow / floater-point
# terms that still run only on the water mesh.
class_name SurfaceField
extends RefCounted

const GRID_W: int = 64
const GRID_H: int = 36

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
var _rgba_buf: PackedFloat32Array = PackedFloat32Array()
var _work_slot: Array = []
var _xs: PackedFloat32Array = PackedFloat32Array()
var _zs: PackedFloat32Array = PackedFloat32Array()
var _w1_x: PackedFloat32Array = PackedFloat32Array()
var _w2_x: PackedFloat32Array = PackedFloat32Array()
var _w3_x: PackedFloat32Array = PackedFloat32Array()
var _out_x: PackedFloat32Array = PackedFloat32Array()
var _task_id: int = -1
var _uploaded_once: bool = false


func _init(half_w: float = 6.0, half_d: float = 3.0) -> void:
	_half_w = maxf(half_w, 0.5)
	_half_d = maxf(half_d, 0.5)
	_heights.resize(GRID_W * GRID_H)
	_rgba_buf.resize(GRID_W * GRID_H * 4)
	_work_slot = [PackedFloat32Array()]
	_xs.resize(GRID_W)
	_zs.resize(GRID_H)
	_w1_x.resize(GRID_W)
	_w2_x.resize(GRID_W)
	_w3_x.resize(GRID_W)
	_out_x.resize(GRID_W)
	for i in GRID_W:
		_xs[i] = lerpf(-_half_w, _half_w, float(i) / float(GRID_W - 1))
	for j in GRID_H:
		_zs[j] = lerpf(-_half_d, _half_d, float(j) / float(GRID_H - 1))
	_img = Image.create(GRID_W, GRID_H, false, Image.FORMAT_RGBAF)
	_img.fill(Color(0.0, 0.0, 0.0, 1.0))
	_tex = ImageTexture.create_from_image(_img)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


func flush() -> void:
	_join_worker()


func _join_worker() -> void:
	if _task_id >= 0:
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1


func _upload_buffer(buf: PackedFloat32Array) -> void:
	if _img == null or _tex == null:
		return
	_img.set_data(GRID_W, GRID_H, false, Image.FORMAT_RGBAF, buf.to_byte_array())
	_tex.update(_img)
	_uploaded_once = true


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
	_join_worker()
	_compute_into(_rgba_buf, time_s, outflow_uv, outflow_strength, floater_cover)
	_upload_buffer(_rgba_buf)


func step_async(time_s: float, outflow_uv: Vector2, outflow_strength: float,
		floater_cover: float) -> void:
	if _img == null:
		return
	if not _uploaded_once:
		step(time_s, outflow_uv, outflow_strength, floater_cover)
		return
	if _task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_task_id):
			return
		WorkerThreadPool.wait_for_task_completion(_task_id)
		_task_id = -1
		var done_buf: PackedFloat32Array = _work_slot[0]
		if done_buf.size() == GRID_W * GRID_H * 4:
			_rgba_buf = done_buf
			_upload_buffer(_rgba_buf)
	# Bind only built-in types (no GDScript Object ref) so WorkerThreadPool
	# shutdown can never touch GDScriptInstance after language teardown.
	_task_id = WorkerThreadPool.add_task(_compute_static.bind(
		_work_slot, _xs, _zs, _half_w, _half_d,
		time_s, outflow_uv.x, outflow_uv.y, outflow_strength, floater_cover))


static func _compute_static(out_slot: Array, xs: PackedFloat32Array, zs: PackedFloat32Array,
		half_w: float, half_d: float, time_s: float, ox: float, oz: float,
		outflow_strength: float, floater_cover: float) -> void:
	var cover: float = clampf(floater_cover, 0.0, 1.0)
	var amp_scale: float = lerpf(1.0, FLOATER_DAMP_FLOOR, cover)
	var damp_a: float = amp_scale
	var ws: float = WAVE_SCALE
	var spd: float = WAVE_SPEED
	var t: float = time_s
	var calm_scale: float = lerpf(1.0, 0.12, POND_CALM) * WAKE_AMP * amp_scale
	var c1: float = WAVE_AMPLITUDE * 0.52 * calm_scale
	var c2: float = WAVE_AMPLITUDE * 0.33 * calm_scale
	var c3: float = WAVE2_AMPLITUDE * calm_scale
	var has_outflow: bool = outflow_strength > 0.0001
	var t_s1: float = t * spd
	var t_s2: float = t * spd * 1.05
	var t_s3: float = t * spd * 2.1
	var t_out: float = t * spd * 3.0
	var w1_x := PackedFloat32Array()
	var w2_x := PackedFloat32Array()
	var w3_x := PackedFloat32Array()
	var out_x := PackedFloat32Array()
	w1_x.resize(GRID_W)
	w2_x.resize(GRID_W)
	w3_x.resize(GRID_W)
	if has_outflow:
		out_x.resize(GRID_W)
	for i in GRID_W:
		var x: float = xs[i]
		w1_x[i] = sin(x * ws + t_s1) * c1
		w2_x[i] = sin(x * ws * 1.55 - t_s2) * c2
		w3_x[i] = sin(x * ws * 3.2 + t_s3) * c3
		if has_outflow:
			out_x[i] = (WAVE_AMPLITUDE * 1.4 + sin(t_out + x * 4.0) * 0.012) * outflow_strength
	var heights := PackedFloat32Array()
	heights.resize(GRID_W * GRID_H)
	var tz1: float = t * spd * 0.74
	var tz2: float = t * spd * 0.88
	var tz3: float = t * spd * 1.9
	for j in GRID_H:
		var z: float = zs[j]
		var z1: float = cos(z * ws * 0.91 - tz1)
		var z2: float = sin(z * ws * 1.35 + tz2)
		var z3: float = cos(z * ws * 2.8 - tz3)
		var row: int = GRID_W * j
		var dz_out: float = z - oz
		var dz2_out: float = dz_out * dz_out
		var row_out: bool = has_outflow and dz2_out < 7.0
		for i in GRID_W:
			var h: float = w1_x[i] * z1 + w2_x[i] * z2 + w3_x[i] * z3
			if row_out:
				var dx_o: float = xs[i] - ox
				var d2: float = dx_o * dx_o + dz2_out
				if d2 < 7.0:
					h += out_x[i] * exp(-d2 * 1.8)
			heights[row + i] = h
	var out_rgba := PackedFloat32Array()
	out_rgba.resize(GRID_W * GRID_H * 4)
	var inv_dx: float = float(GRID_W - 1) / (half_w * 2.0)
	var inv_dz: float = float(GRID_H - 1) / (half_d * 2.0)
	var inv_2dx: float = inv_dx * 0.5
	var inv_2dz: float = inv_dz * 0.5
	var k: int = 0
	for j in GRID_H:
		var row: int = GRID_W * j
		var row_m: int = GRID_W * (j - 1 if j > 0 else 0)
		var row_p: int = GRID_W * (j + 1 if j < GRID_H - 1 else GRID_H - 1)
		var dz_s: float = inv_2dz if (j > 0 and j < GRID_H - 1) else inv_dz
		for i in GRID_W:
			var im: int = i - 1 if i > 0 else 0
			var ip: int = i + 1 if i < GRID_W - 1 else GRID_W - 1
			var dx_s: float = inv_2dx if (i > 0 and i < GRID_W - 1) else inv_dx
			out_rgba[k] = (heights[row + ip] - heights[row + im]) * dx_s
			out_rgba[k + 1] = (heights[row_p + i] - heights[row_m + i]) * dz_s
			out_rgba[k + 2] = heights[row + i]
			out_rgba[k + 3] = damp_a
			k += 4
	out_slot[0] = out_rgba


func _compute_into(out_rgba: PackedFloat32Array, time_s: float, outflow_uv: Vector2,
		outflow_strength: float, floater_cover: float) -> void:
	var cover: float = clampf(floater_cover, 0.0, 1.0)
	var amp_scale: float = lerpf(1.0, FLOATER_DAMP_FLOOR, cover)
	var damp_a: float = amp_scale
	var ws: float = WAVE_SCALE
	var spd: float = WAVE_SPEED
	var t: float = time_s
	var calm_scale: float = lerpf(1.0, 0.12, POND_CALM) * WAKE_AMP * amp_scale
	var c1: float = WAVE_AMPLITUDE * 0.52 * calm_scale
	var c2: float = WAVE_AMPLITUDE * 0.33 * calm_scale
	var c3: float = WAVE2_AMPLITUDE * calm_scale
	var has_outflow: bool = outflow_strength > 0.0001
	var ox: float = outflow_uv.x
	var oz: float = outflow_uv.y
	var t_s1: float = t * spd
	var t_s2: float = t * spd * 1.05
	var t_s3: float = t * spd * 2.1
	var t_out: float = t * spd * 3.0
	for i in GRID_W:
		var x: float = _xs[i]
		_w1_x[i] = sin(x * ws + t_s1) * c1
		_w2_x[i] = sin(x * ws * 1.55 - t_s2) * c2
		_w3_x[i] = sin(x * ws * 3.2 + t_s3) * c3
		if has_outflow:
			_out_x[i] = (WAVE_AMPLITUDE * 1.4 + sin(t_out + x * 4.0) * 0.012) * outflow_strength
	var tz1: float = t * spd * 0.74
	var tz2: float = t * spd * 0.88
	var tz3: float = t * spd * 1.9
	for j in GRID_H:
		var z: float = _zs[j]
		var z1: float = cos(z * ws * 0.91 - tz1)
		var z2: float = sin(z * ws * 1.35 + tz2)
		var z3: float = cos(z * ws * 2.8 - tz3)
		var row: int = GRID_W * j
		var dz_out: float = z - oz
		var dz2_out: float = dz_out * dz_out
		var row_out: bool = has_outflow and dz2_out < 7.0
		for i in GRID_W:
			var h: float = _w1_x[i] * z1 + _w2_x[i] * z2 + _w3_x[i] * z3
			if row_out:
				var dx_o: float = _xs[i] - ox
				var d2: float = dx_o * dx_o + dz2_out
				if d2 < 7.0:
					h += _out_x[i] * exp(-d2 * 1.8)
			_heights[row + i] = h
	var inv_dx: float = float(GRID_W - 1) / (_half_w * 2.0)
	var inv_dz: float = float(GRID_H - 1) / (_half_d * 2.0)
	var inv_2dx: float = inv_dx * 0.5
	var inv_2dz: float = inv_dz * 0.5
	var k: int = 0
	for j in GRID_H:
		var row: int = GRID_W * j
		var row_m: int = GRID_W * (j - 1 if j > 0 else 0)
		var row_p: int = GRID_W * (j + 1 if j < GRID_H - 1 else GRID_H - 1)
		var dz_s: float = inv_2dz if (j > 0 and j < GRID_H - 1) else inv_dz
		for i in GRID_W:
			var im: int = i - 1 if i > 0 else 0
			var ip: int = i + 1 if i < GRID_W - 1 else GRID_W - 1
			var dx_s: float = inv_2dx if (i > 0 and i < GRID_W - 1) else inv_dx
			out_rgba[k] = (_heights[row + ip] - _heights[row + im]) * dx_s
			out_rgba[k + 1] = (_heights[row_p + i] - _heights[row_m + i]) * dz_s
			out_rgba[k + 2] = _heights[row + i]
			out_rgba[k + 3] = damp_a
			k += 4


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