# AquariumVisuals — lightweight coordinator for the 50-item visual polish pass.
# Attached as a child of World; ticked from world._process at 10 Hz for cosmetics.

extends Node3D
class_name AquariumVisuals

const TICK_INTERVAL: float = 0.1
const SLIME_CAP: int = 96
const SPARKLE_CAP: int = 12
const FLOATER_SHADOW_CAP: int = 64
# Must match the floater_pts array size in water.gdshader.
const FLOATER_MASK_CAP: int = 32

var _world: Node3D
var _sim: Node
var _cfg: Node
var _accum: float = 0.0
var _glass_mat: ShaderMaterial
var _glass_root: Node3D
var _glass_walls: Array[MeshInstance3D] = []
var _compaction: Dictionary = {}
var _slime_marks: Array[MeshInstance3D] = []
var _mineral_streaks: Array[MeshInstance3D] = []
var _floater_shadows: Array[MeshInstance3D] = []
var _floater_mask_pts: PackedVector4Array = PackedVector4Array()

var _haze_particles: GPUParticles3D
var _debris_particles: GPUParticles3D
var _rain_particles: GPUParticles3D
var _condensation_particles: GPUParticles3D
var _current_ribbons: GPUParticles3D
var _gas_escape_particles: GPUParticles3D
var _snow_particles: GPUParticles3D
var _snow_mote_mat: ShaderMaterial
var _snow_flow_mat: ShaderMaterial
var _near_motes: GPUParticles3D
var _filter_cavitation_t: float = 0.0
var _gas_escape_t: float = 0.0
var _rain_t: float = 0.0
var _sparkle_t: float = 0.0
var _screenshot_boost_t: float = 0.0
var _pearl_tick_cd: float = 0.0
var _air_pulse: float = 0.0
var _seasonal_hue: float = 0.0
var _active_ripples: int = 0
const MAX_RIPPLES: int = 24


func setup(world: Node3D, sim: Node) -> void:
	_world = world
	_sim = sim
	_cfg = AppServices.tank_config()
	_seasonal_hue = _compute_seasonal_hue()
	_build_ambient_emitters()
	_build_waterline_tick()


func _build_waterline_tick() -> void:
	if _world == null:
		return
	# Curved vessels have no flat front pane to run a tick along.
	var shape: String = String(_world.TANK_SHAPE)
	if shape == "cylinder" or shape == "sphere":
		return
	# Size the tick to the FRONT PANE, not to TANK_HALF_W. Those are the
	# same on a box and very different on a hex, whose front pane is far
	# narrower than its bounding box - a full-width bar there hangs two
	# units out past the glass on each side and reads as a stray line
	# through the tank. The old code guarded cylinders and spheres for
	# exactly this reason and simply did not think of the hex.
	if not _world.has_method("_tank_footprint_corners"):
		return
	var edge: Dictionary = TankFootprint.front_edge_of(
		_world._tank_footprint_corners())
	if not bool(edge.get("ok", false)):
		return
	var span: float = maxf(0.2, float(edge["length"]) - 0.8)
	var mid: Vector3 = edge["mid"]
	var mi := MeshInstance3D.new()
	mi.name = "WaterlineTick"
	mi.mesh = VoxelMat.get_box(Vector3(span, 0.04, 0.04))
	mi.material_override = VoxelMat.make(Color8(170, 210, 230))
	_world.add_child(mi)
	mi.position = Vector3(mid.x, float(_world.WATER_HEIGHT), mid.z - 0.03)
	mi.rotation.y = float(edge["yaw"])


func register_glass(root: Node3D, mat: ShaderMaterial) -> void:
	_glass_root = root
	_glass_mat = mat
	_glass_walls.clear()
	_collect_glass_meshes(root)
	_add_glass_rim_bevels(root)


func tick(dt: float, ambient_due: bool) -> void:
	if ambient_due and _sim != null and _sim.has_method("_get_camera") and _world != null:
		var cam: Camera3D = _sim._get_camera()
		if cam != null:
			var tank_mid: Vector3 = _world.global_position + Vector3(0.0, 3.5, 0.0)
			if cam.global_position.distance_to(tank_mid) > 18.0 \
					and not cam.is_position_in_frustum(tank_mid):
				return
	if not ambient_due or _world == null:
		if _screenshot_boost_t > 0.0:
			_screenshot_boost_t = maxf(0.0, _screenshot_boost_t - dt)
		return
	_accum += dt
	if _accum < TICK_INTERVAL:
		return
	# `dt` passed from World is already sim-scaled (`adt`); step using the
	# accumulated sim-scaled interval instead of multiplying time_scale twice.
	var sdt: float = _accum
	_accum = 0.0
	_update_glass_cosmetics(sdt)
	_tune_current_ribbons()
	_update_bubble_tints()
	_maybe_gas_escape(sdt)
	_maybe_filter_cavitation(sdt)
	_pulse_airstone(sdt)
	_pearl_tick_cd = maxf(0.0, _pearl_tick_cd - sdt)
	_maybe_rain_on_glass(sdt)
	_maybe_glass_sparkle(sdt)
	_update_god_ray_occlusion()
	_cleanup_slime()
	_sync_floater_shadows()
	if _screenshot_boost_t > 0.0:
		_screenshot_boost_t = maxf(0.0, _screenshot_boost_t - dt)


func apply_ambient_scale(amount_scale: float) -> void:
	var emitters: Array[GPUParticles3D] = [
		_haze_particles, _debris_particles, _snow_particles,
		_current_ribbons, _rain_particles, _condensation_particles,
	]
	var k: float = clampf(amount_scale, 0.0, 1.5)
	for p in emitters:
		if p == null or not is_instance_valid(p):
			continue
		if not p.has_meta("base_amount"):
			p.set_meta("base_amount", p.amount)
		if k < 0.02:
			p.amount = 1
			p.emitting = false
		else:
			p.emitting = true
			p.amount = maxi(1, int(round(float(p.get_meta("base_amount")) * k)))


func begin_screenshot_boost(duration: float = 3.0) -> void:
	# Light bump only. Rewriting the water shader and turning on macro blur
	# stuck after the shot — the camera button had nothing left to undo.
	_screenshot_boost_t = duration


func screenshot_boost_active() -> bool:
	return _screenshot_boost_t > 0.0


func play_pearl_tick(pos: Vector3) -> void:
	if _pearl_tick_cd > 0.0:
		return
	_pearl_tick_cd = 0.35
	var audio: Node = get_node_or_null("/root/Audio")
	if audio != null and audio.has_method("play_bubble_sfx"):
		var pan: float = 0.0
		if _world != null:
			pan = clampf(pos.x / maxf(float(_world.TANK_HALF_W), 0.1), -1.0, 1.0)
		audio.play_bubble_sfx(0.08, pan)


func seasonal_palette_shift() -> float:
	var cfg: Node = null
	if _world != null and _world.is_inside_tree():
		cfg = AppServices.tank_config()
	var season: String = String(WorldAtmosphere.seasonal_light_for(cfg).get("name", "autumn"))
	return WorldAtmosphere.palette_hue(season)


func set_biolum_mote_lights(pts: Array) -> void:
	if _snow_mote_mat == null:
		return
	var packed: Array[Vector4] = []
	packed.resize(4)
	for i in 4:
		packed[i] = pts[i] if i < pts.size() and pts[i] is Vector4 else Vector4.ZERO
	_snow_mote_mat.set_shader_parameter("biolum_pts", packed)


func sync_snow_density(transmittance: float, mulm: float = 0.0, night: float = 0.0, preset: String = "") -> void:
	if _snow_particles == null or not is_instance_valid(_snow_particles):
		return
	var murk: float = clampf(1.0 - transmittance, 0.0, 1.0)
	var mature: float = clampf(mulm * 0.65 + murk * 0.35, 0.0, 1.0)
	var count: float = lerpf(16.0, 130.0, mature)
	count *= lerpf(1.0, 0.5, clampf(night, 0.0, 1.0))
	count *= _snow_lod_scale()
	_snow_particles.amount = int(count)
	_snow_particles.emitting = _snow_particles.amount > 0
	var slow: float = 0.4 if AccessibilityRuntime.reduced_motion_enabled() else 1.0
	if _snow_flow_mat != null:
		_snow_flow_mat.set_shader_parameter("motion_scale", slow)
	if _snow_mote_mat != null:
		_snow_mote_mat.set_shader_parameter("tumble_speed", slow)
		_snow_mote_mat.set_shader_parameter("night_glint", clampf(night, 0.0, 1.0))
		_snow_mote_mat.set_shader_parameter("mote_color", _mote_color_for(preset))
	_sync_near_motes()


func _snow_lod_scale() -> float:
	if _snow_particles == null or not is_inside_tree():
		return 1.0
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return 1.0
	if not cam.is_position_in_frustum(_snow_particles.global_position):
		return 0.5
	return 1.0


func _mote_color_for(preset: String) -> Color:
	if preset == "peat" or preset == "tea":
		return Color(0.86, 0.62, 0.32, 1.0)
	if preset == "lagoon" or preset == "moonpool" or preset == "glacier":
		return Color(0.94, 0.96, 0.98, 1.0)
	return Color(0.72, 0.82, 0.74, 1.0)


func _sync_near_motes() -> void:
	var photo_on: bool = screenshot_boost_active()
	if _world != null and bool(_world.get_meta("photo_motes", false)):
		photo_on = true
	if not photo_on:
		if _near_motes != null and is_instance_valid(_near_motes):
			_near_motes.emitting = false
		return
	if _near_motes == null or not is_instance_valid(_near_motes):
		var cam := _world.get_viewport().get_camera_3d() if _world != null else null
		var at := cam.global_position if cam != null else Vector3(0, 3, 6)
		_near_motes = _make_box_emitter("NearLensMotes", 3, 6.0,
			at, Vector3(0.35, 0.2, 0.15),
			Vector3(0, -0.02, 0), 0.0, 0.02, Color(0.9, 0.92, 0.88, 0.2))
		var box := _near_motes.draw_pass_1 as BoxMesh
		if box != null:
			box.size = Vector3(0.16, 0.16, 0.04)
	_near_motes.emitting = true


func record_compaction(x: float, z: float, amount: float = 0.02) -> void:
	var key: Vector2i = Vector2i(int(floor(x * 2.0)), int(floor(z * 2.0)))
	_compaction[key] = clampf(float(_compaction.get(key, 0.0)) + amount, 0.0, 1.0)
	if _world != null and _world.has_method("tint_substrate_cell"):
		_world.tint_substrate_cell(x, z, Color(0.72, 0.68, 0.58), float(_compaction[key]) * 0.48)


func spawn_splash_column(pos: Vector3) -> void:
	var column := GPUParticles3D.new()
	column.amount = 8
	column.lifetime = 0.42
	column.one_shot = true
	column.explosiveness = 1.0
	column.local_coords = false
	column.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.9
	pm.initial_velocity_max = 1.5
	pm.gravity = Vector3(0, -2.2, 0)
	pm.spread = 8.0
	pm.scale_min = 0.25
	pm.scale_max = 0.45
	column.process_material = pm
	var mesh := SphereMesh.new()
	mesh.radius = 0.018
	mesh.height = 0.05
	mesh.radial_segments = 4
	mesh.rings = 2
	mesh.material = VoxelMat.make_bubble(Color(0.92, 0.97, 1.0, 0.5))
	column.draw_pass_1 = mesh
	_world.add_child(column)
	column.finished.connect(column.queue_free)


func spawn_splash_crown(pos: Vector3) -> void:
	if _world == null:
		return
	var surf := Vector3(pos.x, _world.WATER_HEIGHT - 0.03, pos.z)
	var drops := GPUParticles3D.new()
	drops.amount = 10
	drops.lifetime = 0.55
	drops.one_shot = true
	drops.explosiveness = 1.0
	drops.local_coords = false
	drops.position = surf
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.35
	pm.gravity = Vector3(0, -3.4, 0)
	pm.spread = 62.0
	pm.scale_min = 0.2
	pm.scale_max = 0.4
	drops.process_material = pm
	var drop_mesh := SphereMesh.new()
	drop_mesh.radius = 0.02
	drop_mesh.height = 0.04
	drop_mesh.radial_segments = 4
	drop_mesh.rings = 2
	drop_mesh.material = VoxelMat.make_bubble(Color(0.9, 0.97, 1.0, 0.45))
	drops.draw_pass_1 = drop_mesh
	_world.add_child(drops)
	drops.finished.connect(drops.queue_free)
	if _world.has_method("spawn_burst_ripple"):
		_world.spawn_burst_ripple(surf, 1.05)
		var count := randi_range(8, 12)
		for i in count:
			var ang := TAU * float(i) / float(count)
			var land := surf + Vector3(cos(ang), 0.0, sin(ang)) * randf_range(0.22, 0.55)
			_world.spawn_burst_ripple(land, 0.42)


func spawn_pop_spray(pos: Vector3) -> void:
	var p := GPUParticles3D.new()
	p.amount = 4
	p.lifetime = 0.35
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.position = Vector3(pos.x, _world.WATER_HEIGHT - 0.02, pos.z)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0, -1.2, 0)
	pm.spread = 35.0
	pm.scale_min = 0.15
	pm.scale_max = 0.35
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.025
	bm.height = 0.05
	bm.radial_segments = 4
	bm.rings = 2
	bm.material = VoxelMat.make_bubble(Color(0.9, 0.97, 1.0, 0.35))
	p.draw_pass_1 = bm
	_world.add_child(p)
	p.emitting = true
	get_tree().create_timer(0.6).timeout.connect(p.queue_free)


func _release_slime_mark(mi: MeshInstance3D) -> void:
	_slime_marks.erase(mi)
	if is_instance_valid(mi):
		mi.queue_free()


# Resolve a slime-mark by instance id and release it. Bound to SceneTreeTimers
# so the timer's target is self (auto-disconnected on free) instead of a
# capturing lambda.
func _release_slime_mark_by_id(mid: int) -> void:
	var n: Object = instance_from_id(mid)
	if n is MeshInstance3D:
		_release_slime_mark(n)


func _pop_slime_mark() -> void:
	while not _slime_marks.is_empty():
		var old = _slime_marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
			return


func spawn_snail_slime(pos: Vector3, wall_n: Vector3) -> void:
	spawn_snail_slime_at(pos + wall_n * 0.02, wall_n)


func spawn_snail_slime_at(anchor: Vector3, wall_n: Vector3 = Vector3.UP) -> void:
	if _slime_marks.size() >= SLIME_CAP:
		_pop_slime_mark()
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMat.get_box(Vector3(0.08, 0.05, 0.015))
	var n: Vector3 = wall_n.normalized() if wall_n.length_squared() > 0.01 else Vector3.UP
	var up: Vector3 = Vector3.UP if absf(n.dot(Vector3.UP)) < 0.85 else Vector3.RIGHT
	mi.basis = Basis.looking_at(n, up)
	# Duplicate the cached material so a fade tween on this mark doesn't
	# alpha-down every other slime mark sharing the cache entry. Then
	# tween the mark from its full alpha down to zero over the lifetime
	# so the trail visibly *recedes* behind the snail instead of all
	# marks popping out simultaneously at the end of the 14s window.
	var base_mat: ShaderMaterial = VoxelMat.make(Color(0.84, 0.92, 0.88, 0.42))
	var mat: ShaderMaterial = base_mat.duplicate()
	mi.material_override = mat
	mi.position = anchor
	if _glass_root != null:
		_glass_root.add_child(mi)
	else:
		_world.add_child(mi)
	_slime_marks.append(mi)
	# Hold full alpha for the first ~30% of the mark's life, then fade
	# linearly to zero over the remaining 70%. The fifo will pop the
	# oldest if SLIME_CAP is hit before the tween completes anyway.
	const LIFETIME: float = 70.0
	var tw := create_tween()
	tw.tween_interval(LIFETIME * 0.30)
	var start_col: Color = VoxelMat.read_albedo(mat, Color(0.84, 0.92, 0.88, 0.42))
	var end_col: Color = Color(start_col.r, start_col.g, start_col.b, 0.0)
	tw.tween_property(mat, "shader_parameter/albedo", end_col, LIFETIME * 0.70)
	# Bind the instance id (an int, never freed) to a method on self. The
	# connection target is self, so when this node is freed mid-timer (scene
	# reload) Godot drops the connection cleanly — a capturing lambda would
	# instead spam "Lambda capture was freed", and .bind(mi) would hit a
	# type-coercion error once the MeshInstance3D is gone.
	get_tree().create_timer(LIFETIME).timeout.connect(
		_release_slime_mark_by_id.bind(mi.get_instance_id()))


func spawn_snail_bubble(pos: Vector3) -> void:
	if randf() > 0.35:
		return
	_spawn_bubble_at(pos, 0.02)


# #322: always-on bubble for nest building (no random drop).
func spawn_nest_bubble(pos: Vector3) -> void:
	for i in 6:
		var col: int = i % 3
		var row: int = int(float(i) / 3.0)
		_spawn_bubble_at(pos + Vector3(float(col) * 0.035 - 0.035, 0.0, float(row) * 0.035), 0.02)
	for k in 3:
		var dot := MeshInstance3D.new()
		dot.mesh = VoxelMat.get_box(Vector3(0.012, 0.012, 0.012))
		dot.material_override = VoxelMat.make_fauna(Color8(230, 170, 70))
		dot.position = pos + Vector3((float(k) - 1.0) * 0.02, -0.01, 0.01)
		if _world != null:
			_world.add_child(dot)
			var st: SceneTree = _world.get_tree()
			if st != null:
				st.create_timer(8.0).timeout.connect(dot.queue_free)


func _spawn_bubble_at(pos: Vector3, radius: float) -> void:
	var min_r: float = 0.04
	if _world != null and _world.has_method("min_pixel_world"):
		min_r = maxf(min_r, float(_world.call("min_pixel_world")))
	radius = maxf(radius, min_r)
	var p := GPUParticles3D.new()
	p.amount = 1
	p.lifetime = 1.2
	p.one_shot = true
	p.explosiveness = 1.0
	p.local_coords = false
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.12
	pm.initial_velocity_max = 0.22
	pm.gravity = Vector3(0, 0.45, 0)
	pm.spread = 8.0
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = radius
	bm.height = radius * 2.0
	bm.radial_segments = 4
	bm.rings = 2
	bm.material = VoxelMat.make_bubble()
	p.draw_pass_1 = bm
	_world.add_child(p)
	p.emitting = true
	var flatten := p.create_tween()
	flatten.tween_interval(0.85)
	flatten.tween_property(p, "scale", Vector3(1.7, 0.12, 1.7), 0.2)
	var main: Node = _world.get_parent().get_parent() if _world != null else null
	var audio: Node = main.get_node_or_null("AmbientAudio") if main != null else null
	if audio != null and audio.has_method("play_bubble_sfx"):
		audio.play_bubble_sfx(randf_range(0.1, 0.24), clampf((pos.x / maxf(float(_world.TANK_HALF_W), 0.1)), -1.0, 1.0))
	var st: SceneTree = _world.get_tree() if _world != null else null
	if st != null:
		st.create_timer(1.5).timeout.connect(p.queue_free)
	else:
		p.queue_free()


func spawn_predation_flash(pos: Vector3) -> void:
	# A short-lived bright burst at the bite site. Reads as the visceral
	# "kill landed" beat — distinct from the steady waste-spawning that
	# happens after. Just an expanding warm-white sphere with a fade
	# tween; cheap enough we never cap the spawn rate (predation events
	# are sparse to begin with, throttled by sim food chains).
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.18
	sm.height = 0.36
	sm.radial_segments = 6
	sm.rings = 4
	# Translucent additive-feel material — high luma so the bloom path
	# in palette_quantize lifts it toward warm white at any time of day.
	# Duplicating so the tween doesn't bleed into other call sites
	# sharing the cached material.
	var mat: ShaderMaterial = VoxelMat.make_translucent(Color(1.0, 0.85, 0.55, 0.85)).duplicate()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	_world.add_child(mi)
	const FLASH_DURATION: float = 0.28
	var tw := create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 1.6, FLASH_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "shader_parameter/albedo",
		Color(1.0, 0.85, 0.55, 0.0), FLASH_DURATION) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


func spawn_burst_ripple_proxy(pos: Vector3) -> void:
	if _active_ripples >= MAX_RIPPLES:
		return
	_active_ripples += 1
	if _world.has_method("spawn_burst_ripple"):
		_world.spawn_burst_ripple(pos)
	get_tree().create_timer(0.8).timeout.connect(_dec_active_ripples)


func _dec_active_ripples() -> void:
	_active_ripples = maxi(0, _active_ripples - 1)


func _stop_gas_escape() -> void:
	if is_instance_valid(_gas_escape_particles):
		_gas_escape_particles.emitting = false


func _stop_rain() -> void:
	if is_instance_valid(_rain_particles):
		_rain_particles.emitting = false
		_rain_particles.amount = 1


func sync_aquatic_uniforms(intensity: float, light_color: Color, water_y: float,
		day_offset: float, shimmer: float) -> void:
	var boost: float = 1.0 + (0.35 if screenshot_boost_active() else 0.0)
	VoxelMat.update_aquatic_uniforms(
		intensity * boost, light_color, water_y, day_offset, shimmer * boost)


func sync_foliage_uniforms(canopy_shade: float, water_y: float, daylight: float,
		flow: Vector3 = Vector3.ZERO, flow_strength: float = 0.0) -> void:
	VoxelMat.update_foliage_uniforms(canopy_shade, water_y, daylight)
	VoxelMat.update_foliage_flow(flow, flow_strength)


func _build_ambient_emitters() -> void:
	if _world == null:
		return
	var wh: float = float(_world.WATER_HEIGHT)
	var sd: float = float(_world.SUBSTRATE_DEPTH)
	var col_h: float = maxf(0.5, wh - sd)
	var hw: float = float(_world.TANK_HALF_W) - 0.6
	var hd: float = float(_world.TANK_HALF_D) - 0.6

	_haze_particles = _make_box_emitter("EvaporationHaze", 6, 3.5,
		Vector3(0, wh - 0.02, 0), Vector3(hw, 0.04, hd),
		Vector3(0, 0.08, 0), 0.0, 0.05, Color(0.85, 0.92, 0.98, 0.08))
	_debris_particles = _make_box_emitter("SurfaceDebris", 8, 5.0,
		Vector3(0, wh - 0.08, 0), Vector3(hw, 0.06, hd),
		Vector3(0, 0, 0), 0.02, 0.06, Color(0.78, 0.82, 0.72, 0.25))
	_rain_particles = _make_rain_emitter()
	_condensation_particles = _make_condensation_emitter()
	_gas_escape_particles = _make_gas_emitter(col_h)
	_current_ribbons = _make_current_ribbons(wh, hw, hd)
	# Suspended particulate ("marine snow"): fine motes drifting slowly down
	# through the whole column, catching the light. Gives the water tangible
	# density. Density is nudged with murkiness in the world ambient tick.
	_snow_particles = _make_box_emitter("MarineSnow", 70, 9.0,
		Vector3(0, sd + col_h * 0.5, 0), Vector3(hw, col_h * 0.48, hd),
		Vector3(0.05, -1.0, 0.03), 0.015, 0.05, Color(0.80, 0.86, 0.86, 0.10))
	# Each mote is a tracer in the water current (REAL_TANK top-10 #4): it
	# rides up the plume, along the surface and down the far glass, and
	# hangs where the water is still.
	var flow_pm := ShaderMaterial.new()
	flow_pm.shader = load("res://shaders/flow_particles.gdshader") as Shader
	flow_pm.set_shader_parameter("emission_center", Vector3(0, sd + col_h * 0.5, 0))
	flow_pm.set_shader_parameter("emission_extents", Vector3(hw, col_h * 0.48, hd))
	flow_pm.set_shader_parameter("volume_min", Vector3(-hw - 0.3, sd - 0.2, -hd - 0.3))
	flow_pm.set_shader_parameter("volume_max", Vector3(hw + 0.3, wh - 0.02, hd + 0.3))
	_snow_flow_mat = flow_pm
	_snow_particles.process_material = flow_pm
	_snow_particles.position = Vector3.ZERO
	_snow_particles.visibility_aabb = AABB(Vector3(-hw - 1.0, sd - 1.0, -hd - 1.0),
		Vector3(hw * 2.0 + 2.0, col_h + 2.0, hd * 2.0 + 2.0))
	# Motes catch the light instead of sitting at one flat grey (mote.gdshader):
	# bright in the beam and around a backlight, a dim fleck in the shade.
	var snow_box := _snow_particles.draw_pass_1 as BoxMesh
	if snow_box != null:
		var flake: float = 0.05
		if _world.has_method("min_pixel_world"):
			flake = maxf(flake, float(_world.call("min_pixel_world")))
		snow_box.size = Vector3(flake, flake, flake)
		var mote_mat := ShaderMaterial.new()
		mote_mat.shader = load("res://shaders/mote.gdshader") as Shader
		mote_mat.set_shader_parameter("water_top", wh)
		mote_mat.set_shader_parameter("water_floor", sd)
		_snow_mote_mat = mote_mat
		snow_box.material = mote_mat


func _make_box_emitter(n: String, amount: int, life: float, pos: Vector3, ext: Vector3,
		dir: Vector3, vmin: float, vmax: float, col: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = n
	p.amount = amount
	p.lifetime = life
	p.preprocess = life * 0.5
	p.local_coords = false
	p.position = pos
	var pm := ParticleProcessMaterial.new()
	pm.direction = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.ZERO
	pm.initial_velocity_min = vmin
	pm.initial_velocity_max = vmax
	pm.gravity = Vector3.ZERO
	pm.spread = 12.0
	if _world.has_method("configure_meniscus_emission"):
		_world.configure_meniscus_emission(pm, ext.y)
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = ext
	p.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.06, 0.06, 0.06)
	bm.material = VoxelMat.make(col)
	p.draw_pass_1 = bm
	_world.add_child(p)
	return p


func _make_rain_emitter() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "RainOnGlass"
	p.amount = 1
	p.emitting = false
	p.lifetime = 0.8
	p.local_coords = false
	p.position = Vector3(0, float(_world.TANK_HEIGHT) * 0.55, float(_world.TANK_HALF_D) + 0.2)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -1, 0.2)
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, -2.0, 0)
	pm.spread = 4.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(float(_world.TANK_HALF_W), 0.5, 0.05)
	p.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.02, 0.18, 0.02)
	bm.material = VoxelMat.make(Color(0.65, 0.75, 0.88, 0.35))
	p.draw_pass_1 = bm
	_world.add_child(p)
	return p


func _make_condensation_emitter() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Condensation"
	p.amount = 10
	p.lifetime = 12.0
	p.preprocess = 6.0
	p.local_coords = false
	p.position = Vector3(0, float(_world.WATER_HEIGHT) * 0.7, float(_world.TANK_HALF_D) - 0.05)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, -0.05, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.02
	pm.gravity = Vector3.ZERO
	pm.spread = 2.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(float(_world.TANK_HALF_W) - 0.5, 1.2, 0.02)
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.018
	bm.height = 0.036
	bm.radial_segments = 4
	bm.rings = 2
	bm.material = VoxelMat.make(Color(0.82, 0.9, 0.96, 0.3))
	p.draw_pass_1 = bm
	_world.add_child(p)
	return p


func _make_gas_emitter(col_h: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "GasEscape"
	p.amount = 3
	p.lifetime = 2.5
	p.preprocess = 1.0
	p.local_coords = false
	p.position = Vector3(0, float(_world.SUBSTRATE_DEPTH) + col_h * 0.02 + 0.15, 0)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.initial_velocity_min = 0.08
	pm.initial_velocity_max = 0.22
	pm.gravity = Vector3(0, 0.35, 0)
	pm.spread = 18.0
	if _world.has_method("configure_meniscus_emission"):
		_world.configure_meniscus_emission(pm, col_h * 0.015 + 0.05)
	else:
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(
			float(_world.TANK_HALF_W) * 0.6, 0.05, float(_world.TANK_HALF_D) * 0.6)
	p.process_material = pm
	var bm := SphereMesh.new()
	bm.radius = 0.025
	bm.height = 0.05
	bm.material = VoxelMat.make_bubble(Color(0.7, 0.82, 0.75, 0.25))
	p.draw_pass_1 = bm
	p.emitting = false
	_world.add_child(p)
	return p


func _make_current_ribbons(wh: float, hw: float, hd: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "CurrentRibbons"
	p.amount = 6
	p.lifetime = 2.8
	p.preprocess = 1.0
	p.local_coords = false
	var x_frac: float = 0.0
	if _cfg != null:
		x_frac = float(_cfg.aeration_x_frac)
	var ax: float = x_frac * (hw - 0.5)
	p.position = Vector3(ax, wh * 0.55, -hd * 0.4)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.1, 0.0, 1.0)
	pm.initial_velocity_min = 0.35
	pm.initial_velocity_max = 0.65
	pm.gravity = Vector3(0, 0, 0)
	pm.spread = 6.0
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.08, col_height_safe(wh), 0.08)
	p.process_material = pm
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.25, 0.55)
	var ribbon_mat := (VoxelMat.make(Color(0.55, 0.72, 0.82, 0.12)).duplicate()) as ShaderMaterial
	bm.material = ribbon_mat
	p.set_meta("ribbon_mat", ribbon_mat)
	p.draw_pass_1 = bm
	_world.add_child(p)
	return p


func _tune_current_ribbons() -> void:
	if _current_ribbons == null or not is_instance_valid(_current_ribbons):
		return
	if _world == null:
		return
	var spd: float = SimGate.sample_flow(_world, _current_ribbons.global_position).length()
	_current_ribbons.emitting = spd > 0.05
	var mesh := _current_ribbons.draw_pass_1 as BoxMesh
	if mesh != null:
		mesh.size = Vector3(0.05, 0.25, lerpf(0.18, 0.95, clampf(spd / 0.4, 0.0, 1.0)))
	var mat: Variant = _current_ribbons.get_meta("ribbon_mat")
	if mat is ShaderMaterial:
		var alpha := lerpf(0.0, 0.22, clampf(spd / 0.35, 0.0, 1.0))
		(mat as ShaderMaterial).set_shader_parameter("albedo", Color(0.55, 0.72, 0.82, alpha))


func col_height_safe(wh: float) -> float:
	return maxf(0.5, wh - float(_world.SUBSTRATE_DEPTH)) * 0.35


func _update_glass_cosmetics(sdt: float) -> void:
	if _glass_mat == null:
		return
	var bloom: float = 0.0
	var bio: float = 0.0
	if _world.get("biofilm_progress") != null:
		bio = float(_world.biofilm_progress)
	if _sim != null:
		bloom = float(_sim.get("bloom_intensity"))
	_glass_mat.set_shader_parameter("biofilm", clampf(bio * 0.85 + bloom * 0.25, 0.0, 0.7))
	var humidity: float = clampf(float(_world.get("tannins")) if _world.get("tannins") != null else 0.0, 0.0, 1.0)
	var condensation: float = humidity * 0.55
	var cfg_v: Variant = _world.get("_cfg_node")
	if cfg_v is Node and String((cfg_v as Node).get("lighting_preset")) == "greenhouse":
		condensation = maxf(condensation, 0.62)
	var lidded: bool = _world.has_method("vessel_style") and float(_world.vessel_style()) == 6.0
	if lidded:
		condensation = maxf(condensation, 0.42)
	_glass_mat.set_shader_parameter("condensation", condensation)
	var evap: float = 0.0
	if not lidded and _sim != null and _sim.has_method("tank_age_days"):
		evap = clampf(float(_sim.tank_age_days()) / 28.0, 0.0, 0.6)
	_glass_mat.set_shader_parameter("mineral_line", evap)
	# REAL_TANK_FIDELITY #21–24 — green dust film + grazing tracks.
	var fid: Variant = _world.get("fidelity") if _world != null else null
	if fid != null and fid is TankFidelityRuntime:
		var fr: TankFidelityRuntime = fid
		var light: float = 0.55
		var nutrients: float = 0.3
		var daylight: float = 0.7
		if _sim != null:
			light = clampf(float(_sim.get("light_level")) if _sim.get("light_level") != null else 0.55, 0.0, 1.0)
			daylight = clampf(float(_sim.get("day_phase")) if _sim.get("day_phase") != null else 0.5, 0.0, 1.0)
			daylight = 1.0 - absf(daylight - 0.5) * 2.0
		if _world.get("substrate_grid") != null:
			nutrients = 0.35
		fr.tick_glass_dust(sdt, light, nutrients, 0.0, daylight)
		_glass_mat.set_shader_parameter("green_dust", fr.glass_dust)
		_glass_mat.set_shader_parameter("dust_panel_bias", fr.dust_panel_bias)
		_glass_mat.set_shader_parameter("graze_tracks", fr.track_uniform_array())
		var salty: bool = false
		if _world.get("_active_substrate_profile") is Dictionary:
			salty = bool((_world.get("_active_substrate_profile") as Dictionary).get("is_saltwater", false))
		var creep: float = clampf(bio * 0.45 + humidity * 0.3, 0.0, 0.7) if salty else 0.0
		_glass_mat.set_shader_parameter("salt_creep", creep)
		_glass_mat.set_shader_parameter("wipe_center", fr.wipe_center)
		_glass_mat.set_shader_parameter("wipe_radius", fr.wipe_radius)
		_glass_mat.set_shader_parameter("clean_sparkle", fr.clean_sparkle)
		_glass_mat.set_shader_parameter("fingerprint_strength", fr.fingerprints)
		_glass_mat.set_shader_parameter("spot_algae", clampf((light - 0.55) * fr.glass_dust * 1.6, 0.0, 1.0))
		_glass_mat.set_shader_parameter("edge_glow", 0.55)
		_glass_mat.set_shader_parameter("chroma_fringe", 0.35)
		var room_lit_v: float = 1.0
		var tank_on_v: float = 1.0
		if _world != null and _world.get("_cfg_node") != null:
			var gcfg: Object = _world.get("_cfg_node")
			room_lit_v = 1.0 - clampf(float(gcfg.get("room_darkness")), 0.0, 1.0)
			tank_on_v = 1.0 if bool(gcfg.get("tank_lights_on")) else 0.0
		_glass_mat.set_shader_parameter("room_reflection_flip",
			clampf(room_lit_v * (1.0 - tank_on_v * 0.9), 0.0, 1.0))
		# HOLISTIC #055/#067 — do not override shape-aware corner_ghost /
		# screen_reflection owned by World._sync_glass_lighting (inside film
		# stays green_dust; reflection is outside).
		_glass_mat.set_shader_parameter("waterline_refract", 0.45)
		_glass_mat.set_shader_parameter("condensation_lower",
			clampf(humidity * 0.4 + (0.25 if bio > 0.3 else 0.0), 0.0, 0.7))
		# REAL_TANK_FIDELITY #61 — scum line scales with floating mat coverage.
		var cover: float = 0.0
		if _world.has_method("floater_coverage"):
			cover = float(_world.floater_coverage())
		_glass_mat.set_shader_parameter("scum_line",
			clampf(cover * 0.95 + bio * 0.15, 0.0, 0.9))
		# HOLISTIC #065 — no bio-seed that washes causal light×nutrient growth.
		if _world.get("_light_fixture_root") != null and is_instance_valid(_world._light_fixture_root):
			var glint_x: float = 0.0
			if _world.has_method("_find_tank_camera"):
				var gcam: Camera3D = _world._find_tank_camera()
				if gcam != null:
					glint_x = sin(gcam.global_rotation.y) * float(_world.TANK_HALF_W) * 0.65
			_glass_mat.set_shader_parameter("fixture_ghost_pos",
				Vector3(glint_x, float(_world.WATER_HEIGHT), 0.0))
			var ghost: float = 0.22 if tank_on_v > 0.5 else 0.0
			_glass_mat.set_shader_parameter("fixture_ghost", ghost)
	var old_tank: bool = false
	if _sim != null:
		old_tank = float(_sim.get("tank_age_s")) / 864.0 > 40.0
	if old_tank and randf() < sdt * 0.002 and _glass_walls.size() > 0:
		_add_mineral_streak()


func _update_bubble_tints() -> void:
	var o2: float = 0.7
	var bloom: float = 0.0
	if _sim != null:
		o2 = float(_sim.get("dissolved_o2"))
		bloom = float(_sim.get("bloom_intensity"))
	var mat := VoxelMat.get_bubble_material()
	mat.set_shader_parameter("o2_tint", clampf((o2 - 0.5) / 0.7, 0.0, 1.0))
	var alpha: float = clampf(0.42 - bloom * 0.12, 0.22, 0.55)
	mat.set_shader_parameter("bubble_color", Color(
		lerpf(0.82, 0.68, bloom * 0.4),
		lerpf(0.92, 0.78, bloom * 0.3),
		lerpf(0.96, 0.82, bloom * 0.2),
		alpha))


func _maybe_gas_escape(sdt: float) -> void:
	_gas_escape_t -= sdt
	if _gas_escape_t > 0.0 or _gas_escape_particles == null:
		return
	if randf() > 0.004:
		return
	_gas_escape_t = randf_range(8.0, 22.0)
	_gas_escape_particles.emitting = true
	_gas_escape_particles.restart()
	var pocket: Vector3 = _gas_escape_particles.global_position
	_spawn_bubble_at(pocket + Vector3(0.0, 0.04, 0.0), 0.055)
	if _world != null and _world.has_method("spawn_substrate_dust"):
		_world.spawn_substrate_dust(pocket)
	get_tree().create_timer(0.4).timeout.connect(_stop_gas_escape)


func _pulse_airstone(dt: float) -> void:
	if _world == null:
		return
	var gear: Variant = _world.get("_flow_equipment")
	if not (gear is Dictionary) or String((gear as Dictionary).get("kind", "")) != "disk":
		return
	_air_pulse += dt
	var on: bool = fmod(_air_pulse, 1.15) < 0.38
	var air := _world.get_node_or_null("Aeration")
	if air == null:
		return
	for child in air.get_children():
		if child is GPUParticles3D:
			(child as GPUParticles3D).speed_scale = 1.0 if on else 0.0


func _maybe_filter_cavitation(sdt: float) -> void:
	if _sim == null or String(_sim.get("aeration_fixture")) != "filter":
		return
	_filter_cavitation_t -= sdt
	if _filter_cavitation_t > 0.0:
		return
	var flow: float = float(_sim.get("aeration_flow_rate"))
	if flow < 0.25 or randf() > 0.003 * flow:
		return
	_filter_cavitation_t = randf_range(8.0, 18.0)
	var intake: Vector3 = _sim.get("filter_intake_pos")
	if intake != Vector3.ZERO:
		const _TransientParticlePoolScript = preload("res://scripts/transient_particle_pool.gd")
		var fizz: Vector3 = intake + Vector3(0, 0.12, 0)
		_TransientParticlePoolScript.burst(_world, "cavitation", fizz)
		for i in 6:
			spawn_snail_bubble(fizz + Vector3(randf_range(-0.08, 0.08), float(i) * 0.03, randf_range(-0.08, 0.08)))


func _maybe_rain_on_glass(sdt: float) -> void:
	if _rain_particles == null:
		return
	_rain_t -= sdt
	if _rain_t > 0.0:
		return
	if randf() > 0.0008:
		return
	_rain_t = randf_range(15.0, 40.0)
	_rain_particles.amount = 12
	_rain_particles.emitting = true
	get_tree().create_timer(1.2).timeout.connect(_stop_rain)


func _maybe_glass_sparkle(sdt: float) -> void:
	if _glass_mat == null or _sim == null:
		return
	_sparkle_t -= sdt
	var dl: float = SimGate.daylight(_sim, 1.0)
	if dl < 0.35:
		_glass_mat.set_shader_parameter("sparkle", 0.0)
		return
	if _sparkle_t <= 0.0 and randf() < 0.02:
		_sparkle_t = 0.15
	_glass_mat.set_shader_parameter("sparkle", 1.0 if _sparkle_t > 0.0 else 0.0)


func _update_god_ray_occlusion() -> void:
	if _world.get("_god_ray_materials") == null:
		return
	var mats: Array = _world._god_ray_materials
	var occ: float = 0.0
	if _sim != null:
		occ = clampf(float(_sim.total_plant_biomass) / 400.0, 0.0, 0.55)
	for m in mats:
		if is_instance_valid(m):
			m.set_shader_parameter("occlusion", occ)


func _collect_glass_meshes(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			_glass_walls.append(c)
		_collect_glass_meshes(c)


func _add_glass_rim_bevels(root: Node3D) -> void:
	if _world == null:
		return
	var th: float = float(_world.TANK_HEIGHT)
	var corners: Array = _world._tank_footprint_corners() if _world.has_method("_tank_footprint_corners") else []
	for c in corners:
		var p: Vector3 = c as Vector3
		var rim := MeshInstance3D.new()
		rim.mesh = VoxelMat.get_box(Vector3(0.14, 0.08, 0.14))
		rim.material_override = VoxelMat.make(Color8(200, 230, 245))
		rim.position = Vector3(p.x, th - 0.04, p.z)
		root.add_child(rim)


func _add_mineral_streak() -> void:
	if _glass_walls.is_empty() or _world == null or _glass_root == null:
		return
	var wall: MeshInstance3D = _glass_walls[randi() % _glass_walls.size()]
	var streak := MeshInstance3D.new()
	streak.mesh = VoxelMat.get_box(Vector3(0.04, randf_range(0.25, 0.65), 0.04))
	streak.material_override = VoxelMat.make(Color8(225, 230, 235))
	var gp: Vector3 = wall.global_position
	var wh: float = float(_world.WATER_HEIGHT)
	# Add to the tree FIRST so the global_position setter doesn't bail out
	# with the "!is_inside_tree()" warning (the setter needs a parent
	# transform to derive the local position).
	_glass_root.add_child(streak)
	streak.global_position = Vector3(
		gp.x + randf_range(-0.1, 0.1),
		randf_range(wh - 0.9, wh - 0.2),
		gp.z + randf_range(-0.1, 0.1))
	_mineral_streaks.append(streak)
	if _mineral_streaks.size() > 28:
		var old = _mineral_streaks.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _cleanup_slime() -> void:
	var i: int = _slime_marks.size() - 1
	while i >= 0:
		if not is_instance_valid(_slime_marks[i]):
			_slime_marks.remove_at(i)
		i -= 1
	while _slime_marks.size() > SLIME_CAP:
		_pop_slime_mark()


func sync_floater_shadows(floaters: Array, substrate_y: float) -> void:
	if _world == null:
		return
	var live: int = 0
	for f in floaters:
		if f is FloatingPlant and (f as FloatingPlant).is_surface_active():
			live += 1
	while _floater_shadows.size() > mini(live, FLOATER_SHADOW_CAP):
		var old = _floater_shadows.pop_back()
		if is_instance_valid(old):
			old.queue_free()
	var idx: int = 0
	for f in floaters:
		if not (f is FloatingPlant) or not (f as FloatingPlant).is_surface_active():
			continue
		if idx >= FLOATER_SHADOW_CAP:
			break
		var fn: Node3D = f as Node3D
		var mi: MeshInstance3D
		if idx < _floater_shadows.size() and is_instance_valid(_floater_shadows[idx]):
			mi = _floater_shadows[idx]
		else:
			mi = _make_floater_shadow()
			if idx < _floater_shadows.size():
				_floater_shadows[idx] = mi
			else:
				_floater_shadows.append(mi)
		mi.global_position = Vector3(fn.position.x, substrate_y + 0.03, fn.position.z)
		var shade: float = clampf(0.55 + fn.position.y * 0.02, 0.45, 0.75)
		var disc: float = 0.42
		if f is FloatingPlant:
			var fp: FloatingPlant = f
			disc = fp.effective_shade_radius() * lerpf(0.9, 1.35, fp.leaf_size / 0.5)
			shade = clampf(0.45 + fp.vitality * 0.35, 0.35, 0.85)
		mi.scale = Vector3(disc * shade, 1.0, disc * shade)
		idx += 1
	_push_floater_mask(floaters)


# Seen from below, the water cap is NEARER than a floater's leaves (they ride
# just above it), so the underside mirror in water.gdshader has to open under
# each canopy or it paints over the whole mat. The same points tell it where
# the still water is, which is where film and trapped bubbles gather.
func _push_floater_mask(floaters: Array) -> void:
	var mat: ShaderMaterial = _world.get("_water_material_ref") as ShaderMaterial
	if mat == null:
		return
	if _floater_mask_pts.size() != FLOATER_MASK_CAP:
		_floater_mask_pts.resize(FLOATER_MASK_CAP)
	var n: int = 0
	for f in floaters:
		if n >= FLOATER_MASK_CAP:
			break
		if not (f is FloatingPlant):
			continue
		var fp: FloatingPlant = f
		if not fp.is_surface_active() or not fp.is_inside_tree():
			continue
		var p: Vector3 = fp.global_position
		_floater_mask_pts[n] = Vector4(p.x, p.z, fp.canopy_radius(), 1.0)
		n += 1
	for i in range(n, FLOATER_MASK_CAP):
		_floater_mask_pts[i] = Vector4.ZERO
	mat.set_shader_parameter("floater_pts", _floater_mask_pts)
	mat.set_shader_parameter("floater_count", n)


func _sync_floater_shadows() -> void:
	if _world == null or _world.get("_floaters") == null:
		return
	sync_floater_shadows(_world._floaters, float(_world.SUBSTRATE_DEPTH))


func _make_floater_shadow() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "FloaterShadow"
	mi.mesh = VoxelMat.get_box(Vector3(0.42, 0.03, 0.42))
	var mat: ShaderMaterial = VoxelMat.make(Color(0.08, 0.14, 0.20, 0.38))
	mi.material_override = mat
	_world.add_child(mi)
	return mi


func _compute_seasonal_hue() -> float:
	var cfg: Node = null
	if _world != null and _world.is_inside_tree():
		cfg = AppServices.tank_config()
	return float(WorldAtmosphere.seasonal_light_for(cfg).get("hue", 0.0))
