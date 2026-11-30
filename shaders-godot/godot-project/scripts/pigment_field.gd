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


func apply_tier(tier: int) -> void:
	_tier = tier
	var sz := _buffer_size()
	if _view_a != null and _view_a.size != sz:
		_view_a.size = sz
	if _view_b != null and _view_b.size != sz:
		_view_b.size = sz
	_set_maccormack()


func _buffer_size() -> Vector2i:
	if _tier >= 2:
		return Vector2i(4, 4)
	if _tier >= 1:
		return Vector2i(192, 108)
	return Vector2i(WIDTH, HEIGHT)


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
	var edge := camera.unproject_position(world_pos + camera.global_transform.basis.x * radius)
	var rad_uv := screen.distance_to(edge) / maxf(vp.x, 1.0)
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
	_set_maccormack()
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
