class_name PigmentField
extends Node

# Ping-pong pigment buffer (BEAUTY_2000 #0211–#0218). Cosmetic only.
# Do not add pigment to save data. The two viewports trade the read and write
# role each step.

const WIDTH := 256
const HEIGHT := 144
const MAX_STAMPS := 32
const STEP_S := 1.0 / 30.0
const MAX_STEPS_PER_FRAME := 4
const SOLID_SIZE := Vector2i(64, 36)
const SOLID_EVERY := 8
const VOXEL_M := 0.32

var _view_a: SubViewport
var _view_b: SubViewport
var _mat_a: ShaderMaterial
var _mat_b: ShaderMaterial
var _read_a: bool = true
var _queue: Array[Dictionary] = []
var _accum: float = 0.0
var _neutral: ImageTexture
var _solid_blank: ImageTexture
var _solid_view: SubViewport
var _solid_rect: TextureRect
var _solid_tick: int = 0
var _solid_generation: int = 0
var _tier: int = 0
var _pending_clear: int = 0
var _steps_taken: int = 0
var _have_prev_view: bool = false
var _reproject_on: bool = false
var _inv_view_proj: Projection = Projection.IDENTITY
var _prev_view_proj: Projection = Projection.IDENTITY
var _current_view_proj: Projection = Projection.IDENTITY
var _plane_point: Vector3 = Vector3.ZERO
var _plane_normal: Vector3 = Vector3(0, 0, 1)
var _cam_pos: Vector3 = Vector3.ZERO
var _pigment_life: float = 14.0
var _tannin: float = 0.0
var _bloom: float = 0.0
var _have_orbit: bool = false
var _orbit_yaw: float = 0.0
var _orbit_pitch: float = 0.0
var _orbit_rate: float = 0.0
var _aspect: float = 16.0 / 9.0


func _ready() -> void:
	var blank := Image.create(4, 4, false, Image.FORMAT_RGBAF)
	blank.fill(Color(0.5, 0.5, 0.0, 0.0))
	_neutral = ImageTexture.create_from_image(blank)
	var black := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	black.fill(Color(0, 0, 0, 1))
	_solid_blank = ImageTexture.create_from_image(black)
	var shader := load("res://shaders/pigment_step.gdshader") as Shader
	_view_a = _make_view("PigmentA", shader)
	_view_b = _make_view("PigmentB", shader)
	_mat_a = _material_of(_view_a)
	_mat_b = _material_of(_view_b)
	_mat_a.set_shader_parameter("flow_tex", _neutral)
	_mat_b.set_shader_parameter("flow_tex", _neutral)
	_mat_a.set_shader_parameter("solid_tex", _solid_blank)
	_mat_b.set_shader_parameter("solid_tex", _solid_blank)
	_solid_view = _make_solid_view()


func tier() -> int:
	return _tier


func apply_tier(next_tier: int) -> void:
	_tier = next_tier
	_apply_buffer_size()
	_set_maccormack()


# Resize both ping-pong buffers when the frame's aspect changes. The same
# call with the same aspect leaves the pigment where it is.
func apply_aspect(aspect: float) -> bool:
	var next := aspect
	if next < 0.2:
		next = 16.0 / 9.0
	var sz := _size_for(next)
	if is_equal_approx(next, _aspect) and _view_a != null and _view_a.size == sz \
			and _view_b != null and _view_b.size == sz:
		return false
	_aspect = next
	return _apply_buffer_size()


func _apply_buffer_size() -> bool:
	var sz := _buffer_size()
	var changed := false
	if _view_a != null and _view_a.size != sz:
		_view_a.size = sz
		changed = true
	if _view_b != null and _view_b.size != sz:
		_view_b.size = sz
		changed = true
	if changed:
		clear()
	return changed


func _buffer_size() -> Vector2i:
	return _size_for(_aspect)


func _size_for(aspect: float) -> Vector2i:
	if _tier >= 2:
		return Vector2i(4, 4)
	var long_side := WIDTH
	if _tier >= 1:
		long_side = 192
	var safe := maxf(aspect, 0.2)
	var wide := long_side
	var tall := int(round(float(long_side) / safe))
	if tall > long_side:
		tall = long_side
		wide = int(round(float(long_side) * safe))
	wide = clampi(wide, 64, long_side)
	tall = clampi(tall, 64, long_side)
	return Vector2i(wide, tall)


func texture() -> Texture2D:
	var src := _view_a if _read_a else _view_b
	if src == null:
		return _neutral
	return src.get_texture()


func stamp(world_pos: Vector3, radius: float, color: Color, strength: float,
		rise: float = 0.0, camera: Camera3D = null) -> void:
	if camera == null or is_zero_approx(strength):
		return
	if camera.is_position_behind(world_pos):
		return
	var screen := camera.unproject_position(world_pos)
	var vp := camera.get_viewport().get_visible_rect().size
	if vp.x < 1.0 or vp.y < 1.0:
		return
	var uv := Vector2(screen.x / vp.x, screen.y / vp.y)
	if uv.x < -0.05 or uv.y < -0.05 or uv.x > 1.05 or uv.y > 1.05:
		return
	var voxel_edge := camera.unproject_position(world_pos + camera.global_transform.basis.x * VOXEL_M)
	var voxel_uv := screen.distance_to(voxel_edge) / maxf(vp.x, 1.0)
	var rad_uv := voxel_uv * (radius / VOXEL_M)
	_queue.append({
		"uv": uv,
		"radius": clampf(rad_uv, 0.004, 0.25),
		"strength": strength,
		"color": color,
		"rise": rise,
	})
	if _queue.size() > MAX_STAMPS:
		_queue.sort_custom(_stronger_stamp)
		_queue.resize(MAX_STAMPS)


static func _stronger_stamp(a: Dictionary, b: Dictionary) -> bool:
	return absf(float(a.get("strength", 0.0))) > absf(float(b.get("strength", 0.0)))


func stamp_count() -> int:
	return _queue.size()


func solid_generation() -> int:
	return _solid_generation


func steps_taken() -> int:
	return _steps_taken


# Remember this frame's camera. sway_pos and sway_roll are the handheld
# offset. When the camera node already carries them, pass already_on_camera
# so the view is not shifted a second time.
func note_camera(cam: Camera3D, plane_point: Vector3, sway_pos: Vector3 = Vector3.ZERO,
		sway_roll: float = 0.0, already_on_camera: bool = false) -> void:
	if cam == null or not is_instance_valid(cam):
		_reproject_on = false
		return
	var xf := cam.global_transform
	if not already_on_camera:
		xf.origin += sway_pos
		if absf(sway_roll) > 0.000001:
			var axis := xf.basis.z
			if axis.length_squared() > 0.000001:
				xf.basis = xf.basis.rotated(axis.normalized(), sway_roll)
	var view_xform := xf.affine_inverse()
	var vp := cam.get_camera_projection() * Projection(view_xform)
	if _have_prev_view:
		_prev_view_proj = _current_view_proj
		_reproject_on = true
	else:
		_prev_view_proj = vp
		_reproject_on = false
	_current_view_proj = vp
	_inv_view_proj = vp.inverse()
	_have_prev_view = true
	_plane_point = plane_point
	var toward := xf.origin - plane_point
	if toward.length_squared() < 0.000001:
		toward = -xf.basis.z
	_plane_normal = toward.normalized()
	_cam_pos = xf.origin
	_note_orbit(cam)


func orbit_rate() -> float:
	return _orbit_rate


func set_pigment_life(seconds: float) -> void:
	_pigment_life = maxf(seconds, 0.05)
	if _mat_a != null:
		_mat_a.set_shader_parameter("pigment_life", _pigment_life)
	if _mat_b != null:
		_mat_b.set_shader_parameter("pigment_life", _pigment_life)


func set_tannin(amount: float) -> void:
	_tannin = clampf(amount, 0.0, 1.0)
	_push_tannin(_mat_a)
	_push_tannin(_mat_b)


func _push_tannin(mat: ShaderMaterial) -> void:
	if mat != null:
		mat.set_shader_parameter("tannin", _tannin)


func set_bacterial_bloom(amount: float) -> void:
	_bloom = clampf(amount, 0.0, 1.0)
	_push_bloom(_mat_a)
	_push_bloom(_mat_b)


func _push_bloom(mat: ShaderMaterial) -> void:
	if mat != null:
		mat.set_shader_parameter("bacterial_bloom", _bloom)


func _note_orbit(cam: Camera3D) -> void:
	var forward := -cam.global_transform.basis.z
	var yaw := atan2(forward.x, forward.z)
	var pitch := asin(clampf(forward.y, -1.0, 1.0))
	if _have_orbit:
		var dyaw := wrapf(yaw - _orbit_yaw, -PI, PI)
		var dpitch := pitch - _orbit_pitch
		_orbit_rate += sqrt(dyaw * dyaw + dpitch * dpitch)
	else:
		_have_orbit = true
	_orbit_yaw = yaw
	_orbit_pitch = pitch


func reproject_uv(uv: Vector2) -> Vector2:
	if not _reproject_on:
		return uv
	var ndc := Vector2(uv.x * 2.0 - 1.0, (1.0 - uv.y) * 2.0 - 1.0)
	var far_h: Vector4 = _inv_view_proj * Vector4(ndc.x, ndc.y, 1.0, 1.0)
	var far_w := far_h.w
	if absf(far_w) < 0.0001:
		far_w = 0.0001
	var far_pos := Vector3(far_h.x, far_h.y, far_h.z) / far_w
	var dir := far_pos - _cam_pos
	var denom := dir.dot(_plane_normal)
	var travel := 0.0
	if absf(denom) > 0.0001:
		travel = (_plane_point - _cam_pos).dot(_plane_normal) / denom
	var hit := _cam_pos + dir * travel
	var prev_h: Vector4 = _prev_view_proj * Vector4(hit.x, hit.y, hit.z, 1.0)
	var prev_w := prev_h.w
	if absf(prev_w) < 0.0001:
		prev_w = 0.0001
	var prev_ndc := Vector2(prev_h.x / prev_w, prev_h.y / prev_w)
	return Vector2(prev_ndc.x * 0.5 + 0.5, 1.0 - (prev_ndc.y * 0.5 + 0.5))


# Classify the world frame into a 64×36 solid mask. The first call writes
# immediately; later calls rewrite every SOLID_EVERY frames.
func note_source(frame_tex: Texture2D) -> void:
	if _tier >= 2 or frame_tex == null or _solid_view == null or _solid_rect == null:
		return
	_solid_tick += 1
	if _solid_generation > 0 and _solid_tick < SOLID_EVERY:
		return
	_solid_tick = 0
	_solid_generation += 1
	_solid_rect.texture = frame_tex
	_solid_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func step(flow_tex: Texture2D, dt: float) -> void:
	if _tier >= 2:
		_queue.clear()
		return
	_accum += maxf(dt, 0.0)
	var taken := 0
	while _accum >= STEP_S and taken < MAX_STEPS_PER_FRAME:
		_accum -= STEP_S
		_advance(flow_tex, STEP_S)
		taken += 1
		_queue.clear()


func _advance(flow_tex: Texture2D, step_dt: float) -> void:
	if _mat_a == null or _mat_b == null:
		return
	var write_mat := _mat_b if _read_a else _mat_a
	var read_view := _view_a if _read_a else _view_b
	var write_view := _view_b if _read_a else _view_a
	write_mat.set_shader_parameter("pigment_prev", read_view.get_texture())
	write_mat.set_shader_parameter("flow_tex", flow_tex if flow_tex != null else _neutral)
	var solids: Texture2D = _solid_blank
	if _solid_view != null and _solid_generation > 0:
		solids = _solid_view.get_texture()
	write_mat.set_shader_parameter("solid_tex", solids)
	write_mat.set_shader_parameter("dt", step_dt)
	write_mat.set_shader_parameter("pigment_life", _pigment_life)
	_push_tannin(write_mat)
	_push_bloom(write_mat)
	_set_maccormack()
	_set_reproject(write_mat)
	var wiping := _pending_clear > 0
	if wiping:
		_pending_clear -= 1
	var wipe := 0.0
	if wiping:
		wipe = 1.0
	write_mat.set_shader_parameter("clear_buf", wipe)
	if wiping:
		write_mat.set_shader_parameter("stamp_count", 0)
	else:
		_push_stamps(write_mat)
	write_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	_read_a = not _read_a
	_steps_taken += 1


func _set_maccormack() -> void:
	var sharp := 0.0
	if _tier == 0:
		sharp = 1.0
	if _mat_a != null:
		_mat_a.set_shader_parameter("maccormack", sharp)
	if _mat_b != null:
		_mat_b.set_shader_parameter("maccormack", sharp)


func _set_reproject(mat: ShaderMaterial) -> void:
	if mat == null:
		return
	var repro := 0.0
	if _reproject_on:
		repro = 1.0
	mat.set_shader_parameter("reproject", repro)
	mat.set_shader_parameter("inv_view_proj", _inv_view_proj)
	mat.set_shader_parameter("prev_view_proj", _prev_view_proj)
	mat.set_shader_parameter("plane_point", _plane_point)
	mat.set_shader_parameter("plane_normal", _plane_normal)
	mat.set_shader_parameter("cam_pos", _cam_pos)
	mat.set_shader_parameter("orbit_rate", _orbit_rate)
	_orbit_rate = 0.0


func clear() -> void:
	_queue.clear()
	_accum = 0.0
	_pending_clear = 2


func prewarm(seconds: float, flow_tex: Texture2D = null) -> void:
	clear()
	var n := clampi(int(round(seconds / STEP_S)), 0, 60)
	for _i in n:
		_advance(flow_tex, STEP_S)
	_queue.clear()


func clear_stamps() -> void:
	_queue.clear()


func _push_stamps(mat: ShaderMaterial) -> void:
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	a.resize(MAX_STAMPS)
	b.resize(MAX_STAMPS)
	var n := mini(_queue.size(), MAX_STAMPS)
	for i in n:
		var s: Dictionary = _queue[i]
		var uv: Vector2 = s.get("uv", Vector2.ZERO)
		a[i] = Vector4(uv.x, uv.y, float(s.get("radius", 0.02)), float(s.get("strength", 0.0)))
		var col: Color = s.get("color", Color.BLACK)
		b[i] = Vector4(col.r, col.g, col.b, float(s.get("rise", 0.0)))
	mat.set_shader_parameter("stamp_count", n)
	mat.set_shader_parameter("stamp_a", a)
	mat.set_shader_parameter("stamp_b", b)


func _make_solid_view() -> SubViewport:
	var view := SubViewport.new()
	view.name = "PigmentSolid"
	view.size = SOLID_SIZE
	view.transparent_bg = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.disable_3d = true
	var rect := TextureRect.new()
	rect.name = "SolidFrame"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = _solid_blank
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/pigment_solid.gdshader") as Shader
	rect.material = mat
	view.add_child(rect)
	add_child(view)
	_solid_rect = rect
	return view


func _make_view(view_name: String, shader: Shader) -> SubViewport:
	var view := SubViewport.new()
	view.name = view_name
	view.size = _buffer_size()
	view.transparent_bg = true
	view.use_hdr_2d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.disable_3d = true
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	rect.material = mat
	view.add_child(rect)
	add_child(view)
	return view


func _material_of(view: SubViewport) -> ShaderMaterial:
	if view == null or view.get_child_count() == 0:
		return null
	var rect := view.get_child(0) as ColorRect
	if rect == null:
		return null
	return rect.material as ShaderMaterial
