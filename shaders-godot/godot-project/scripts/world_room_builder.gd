# Window parallax, weather, and room lighting bleed — extracted from world.gd.
class_name WorldRoomBuilder
extends RefCounted

const SKY_W: float = 7.0
const SKY_H: float = 5.0
# Silhouettes stay in the lower band of the window opening so they read
# through the frame, not as giant voxels from oblique camera angles.
const SILHOUETTE_BASE_Y: float = -SKY_H * 0.44
const SILHOUETTE_MAX_H: float = 0.72

# ---- Room aerial perspective (VISUAL_DIRECTIONS #2) --------------------------
#
# THE BUG THIS REPLACES. world.gd authors a deliberate room value ladder
# (ROOM_VALUE_DESK 0.16 -> ROOM_VALUE_FLOOR 0.80) with a comment explaining
# that surfaces closer than one palette step apart collapse into the same
# colour. The wall comes out of that ladder at roughly luma 87.
#
# Then VoxelMat.make_room hazes it. voxel.gdshader mixes each room fragment
# toward `room_haze_color` by view distance at strength 0.65, and that colour
# was derived from the LIGHT FIXTURE — a warm near-white around luma 229. At
# the wall's view distance the mix factor is ~0.42, so 87 becomes ~147. A
# 2026-09-13 capture measured the wall at p50 143, the mid-water at 147 and
# the substrate at 144: subject, background and floor inside four luminance
# levels of each other.
#
# Aerial perspective is a real effect and worth keeping. What is wrong is its
# TARGET. Distance does not push a surface toward the lamp; it pushes it toward
# the ambient the surface is sitting in, and in a room whose brightest object
# is meant to be the aquarium that ambient is dark and slightly cool. So the
# haze target is built from the room's own shadow with a trace of lamp warmth,
# and then hard-capped: haze may reduce contrast, never raise value.

# Hard ceiling on the luminance (0..1) any room surface may reach after haze.
# Set from the measured baseline: mid-water sat at p50 147/255 = 0.576, and
# FrameMetrics.BACKGROUND_SEPARATION_MIN asks for 40 levels of gap, so the
# room's brightest hazed pixel must land at or under (147 - 40)/255 = 0.4196.
# Rounded down, not up — smoke_room_value_ladder asserts the gap, and a
# ceiling that only just clears it is a ceiling that will not survive the next
# preset someone adds.
const ROOM_HAZE_LUMA_CEILING: float = 0.41
# How much lamp colour survives into the haze target. Enough to keep the room
# reading as warm-lit rather than as neutral fog; not enough to lift it.
const HAZE_LAMP_MIX: float = 0.22


static func luma_of(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


# Scale a colour so its luminance is at most `ceiling`. Scaling rather than
# lerping toward black preserves hue and saturation, which matters because the
# haze target is the only warmth the far wall has left.
static func clamp_luma(c: Color, ceiling: float) -> Color:
	var l: float = luma_of(c)
	if l <= ceiling or l <= 0.0001:
		return c
	var k: float = ceiling / l
	return Color(c.r * k, c.g * k, c.b * k, c.a)


# The colour distant room surfaces recede toward.
#
# `shadow` is the room's own darkest authored surface (the desk, post-ladder),
# `lamp` the fixture colour. Result is capped at ROOM_HAZE_LUMA_CEILING so no
# preset — however bright its light_color — can push the background back up
# through the subject.
static func haze_target(lamp: Color, shadow: Color) -> Color:
	var base: Color = shadow.lerp(lamp, HAZE_LAMP_MIX)
	return clamp_luma(base, ROOM_HAZE_LUMA_CEILING)


# Mirrors voxel.gdshader's room haze so the ceiling can be asserted headlessly
# against the value the player actually sees. Same shape as
# VoxelMat.water_transmittance mirroring apply_water_column.
#
#   fog = smoothstep(near, far, view_z) * strength
#   out = mix(surface, haze, fog)
static func hazed_luma(surface_luma: float, haze_luma: float,
		strength: float, view_z: float,
		near: float = 8.0, far: float = 28.0) -> float:
	var t: float = clampf((view_z - near) / maxf(far - near, 0.001), 0.0, 1.0)
	var fog: float = (t * t * (3.0 - 2.0 * t)) * clampf(strength, 0.0, 1.0)
	return lerpf(surface_luma, haze_luma, fog)


static func build_window(parent: Node3D, wall_z: float, desk_y: float, preset: Dictionary,
		frame_mat: Material) -> Dictionary:
	var sky_y: float = desk_y + 4.5
	var backdrop: String = String(preset.get("window_backdrop", "clouds"))
	var weather: String = String(preset.get("window_weather", "clear"))
	var state: Dictionary = {
		"sky_y": sky_y,
		"wall_z": wall_z,
		"backdrop": backdrop,
		"weather": weather,
		"sky_mat": null,
		"stars": [],
		"parallax_layers": [],
		"city_lights": [],
		"moon": null,
		"rain": null,
		"weather_dim": 1.0,
	}

	_build_sky_plane(parent, wall_z, sky_y, preset, state)
	_build_backdrop_layers(parent, wall_z, sky_y, backdrop, state)
	_build_stars(parent, wall_z, sky_y, state)
	if backdrop == "city":
		_build_city_lights(parent, wall_z, sky_y, state)
	_build_moon(parent, wall_z, sky_y, state)
	state["rain"] = _build_rain(parent, wall_z, sky_y)
	state["snow"] = _build_snow(parent, wall_z, sky_y)
	state["fog"] = _build_fog(parent, wall_z, sky_y)
	var beads: Array = []
	for i in 6:
		var bead := MeshInstance3D.new()
		bead.name = "RainBead"
		bead.mesh = VoxelMat.get_box(Vector3(0.05, 0.08, 0.02))
		var bead_mat := StandardMaterial3D.new()
		bead_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bead_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bead_mat.albedo_color = Color(0.75, 0.84, 0.92, 0.45)
		bead.material_override = bead_mat
		bead.position = Vector3(lerpf(-2.2, 2.2, float(i) / 5.0), sky_y + 0.4 - float(i % 3) * 0.35, wall_z - 0.02)
		bead.visible = false
		parent.add_child(bead)
		beads.append(bead)
	state["beads"] = beads
	state["flash"] = 0.0
	_build_window_frame(parent, wall_z, sky_y, frame_mat)
	return state


static func _silhouette_mat(color: Color) -> ShaderMaterial:
	# Flat unlit cutouts — must not use make_room (haze makes them blow out).
	return VoxelMat.make(color)


static func _add_skyline_pillars(layer: Node3D, wall_z: float, sky_y: float, z_back: float,
		color: Color, count: int, height_scale: float, rng: RandomNumberGenerator) -> void:
	var mat := _silhouette_mat(color)
	var base_y: float = sky_y + SILHOUETTE_BASE_Y
	for pi in count:
		var t: float = float(pi) / float(maxi(1, count - 1))
		var px: float = lerpf(-SKY_W * 0.44, SKY_W * 0.44, t)
		px += sin(float(pi) * 1.9) * 0.12
		var h: float = rng.randf_range(0.18, SILHOUETTE_MAX_H) * height_scale
		var w: float = rng.randf_range(0.28, 0.48)
		var pillar := MeshInstance3D.new()
		pillar.mesh = VoxelMat.get_box(Vector3(w, h, 0.05))
		pillar.material_override = mat
		pillar.set_meta("_season_base", color)
		pillar.position = Vector3(px, base_y + h * 0.5, wall_z - z_back)
		layer.add_child(pillar)


static func _build_sky_plane(parent: Node3D, wall_z: float, sky_y: float,
		preset: Dictionary, state: Dictionary) -> void:
	var sky := MeshInstance3D.new()
	sky.name = "WindowSky"
	sky.mesh = VoxelMat.get_box(Vector3(SKY_W, SKY_H, 0.08))
	var sky_rgb: Array = preset.get("light_color", [255, 235, 200])
	var sky_col := Color8(sky_rgb[0], sky_rgb[1], sky_rgb[2])
	var sky_mat: ShaderMaterial = VoxelMat.make(sky_col).duplicate()
	sky_mat.set_shader_parameter("albedo", sky_col.lightened(0.08))
	sky.material_override = sky_mat
	sky.position = Vector3(0.0, sky_y, wall_z - 0.22)
	parent.add_child(sky)
	# Window value gradient — brighter at the top, bloom shoulder (#21–22).
	var sky_top := MeshInstance3D.new()
	sky_top.name = "WindowSkyTop"
	sky_top.mesh = VoxelMat.get_box(Vector3(SKY_W * 0.92, SKY_H * 0.35, 0.06))
	sky_top.material_override = VoxelMat.make(sky_col.lightened(0.22))
	sky_top.position = Vector3(0.0, sky_y + SKY_H * 0.28, wall_z - 0.18)
	parent.add_child(sky_top)
	state["sky_mat"] = sky_mat


static func _build_stars(parent: Node3D, wall_z: float, sky_y: float, state: Dictionary) -> void:
	var star_positions := [
		Vector3(-2.2, sky_y + 1.6, wall_z - 0.16),
		Vector3(-1.1, sky_y + 0.8, wall_z - 0.16),
		Vector3(0.4, sky_y + 2.0, wall_z - 0.16),
		Vector3(1.8, sky_y + 1.2, wall_z - 0.16),
		Vector3(2.5, sky_y + 0.4, wall_z - 0.16),
		Vector3(-0.6, sky_y + 1.3, wall_z - 0.16),
		Vector3(1.0, sky_y + 0.2, wall_z - 0.16),
	]
	var star_mat := VoxelMat.make(Color8(255, 255, 240))
	var stars: Array = []
	for pos in star_positions:
		var star := MeshInstance3D.new()
		star.mesh = VoxelMat.get_box(Vector3(0.06, 0.06, 0.06))
		star.material_override = star_mat
		star.position = pos
		star.visible = false
		parent.add_child(star)
		stars.append(star)
	state["stars"] = stars


static func _build_backdrop_layers(parent: Node3D, wall_z: float, sky_y: float,
		backdrop: String, state: Dictionary) -> void:
	var layers: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(backdrop) & 0x7fffffff
	match backdrop:
		"forest":
			var specs: Array = [
				{"z": 0.50, "col": Color8(12, 22, 16), "scale": 1.0, "drift": 0.010},
				{"z": 0.44, "col": Color8(18, 30, 22), "scale": 0.82, "drift": 0.016},
				{"z": 0.38, "col": Color8(24, 38, 28), "scale": 0.65, "drift": 0.022},
			]
			for i in specs.size():
				var spec: Dictionary = specs[i]
				var layer := Node3D.new()
				layer.name = "ParallaxForest%d" % i
				_add_skyline_pillars(layer, wall_z, sky_y, spec["z"], spec["col"],
					10, float(spec["scale"]), rng)
				layer.set_meta("drift_scale", float(spec["drift"]))
				parent.add_child(layer)
				layers.append(layer)
		"clouds":
			var layer := Node3D.new()
			layer.name = "ParallaxClouds"
			var cloud_mat := _silhouette_mat(Color8(248, 250, 252))
			var specs := [
				Vector2(-1.6, 0.9), Vector2(0.5, 1.2), Vector2(2.0, 0.5), Vector2(-0.2, 1.6),
			]
			for spec in specs:
				var puff := MeshInstance3D.new()
				var pw: float = rng.randf_range(0.8, 1.4)
				puff.mesh = VoxelMat.get_box(Vector3(pw, pw * 0.22, 0.05))
				puff.material_override = cloud_mat
				puff.position = Vector3(spec.x, sky_y + spec.y, wall_z - 0.36)
				layer.add_child(puff)
			layer.set_meta("drift_scale", 0.018)
			for puff in layer.get_children():
				puff.set_meta("base_x", puff.position.x)
				puff.set_meta("drift_speed", 0.12 + puff.position.y * 0.03)
			parent.add_child(layer)
			layers.append(layer)
		"city":
			var layer := Node3D.new()
			layer.name = "ParallaxCitySilhouette"
			var roof_mat := _silhouette_mat(Color8(22, 24, 32))
			for bi in 9:
				var bx: float = lerpf(-SKY_W * 0.42, SKY_W * 0.42, float(bi) / 8.0)
				var bh: float = rng.randf_range(0.22, 0.58)
				var block := MeshInstance3D.new()
				block.mesh = VoxelMat.get_box(Vector3(rng.randf_range(0.4, 0.7), bh, 0.05))
				block.material_override = roof_mat
				block.position = Vector3(bx, sky_y + SILHOUETTE_BASE_Y + bh * 0.5, wall_z - 0.42)
				layer.add_child(block)
			layer.set_meta("drift_scale", 0.008)
			parent.add_child(layer)
			layers.append(layer)
	state["parallax_layers"] = layers


static func _build_city_lights(parent: Node3D, wall_z: float, sky_y: float,
		state: Dictionary) -> void:
	var lights: Array = []
	var warm := VoxelMat.make(Color8(255, 200, 120))
	for i in 16:
		var dot := MeshInstance3D.new()
		dot.mesh = VoxelMat.get_box(Vector3(0.09, 0.12, 0.05))
		dot.material_override = warm
		dot.position = Vector3(
			randf_range(-SKY_W * 0.38, SKY_W * 0.38),
			sky_y + randf_range(-SKY_H * 0.15, SKY_H * 0.32),
			wall_z - 0.20)
		dot.visible = false
		dot.set_meta("phase", randf() * TAU)
		parent.add_child(dot)
		lights.append(dot)
	state["city_lights"] = lights


static func _build_moon(parent: Node3D, wall_z: float, sky_y: float, state: Dictionary) -> void:
	var moon := MeshInstance3D.new()
	moon.name = "WindowMoon"
	moon.mesh = VoxelMat.get_box(Vector3(0.45, 0.45, 0.05))
	moon.material_override = VoxelMat.make(Color8(240, 238, 220))
	moon.position = Vector3(SKY_W * 0.26, sky_y + SKY_H * 0.18, wall_z - 0.24)
	moon.visible = false
	parent.add_child(moon)
	state["moon"] = moon


static func _build_rain(parent: Node3D, wall_z: float, sky_y: float) -> GPUParticles3D:
	var rain := GPUParticles3D.new()
	rain.name = "WindowRain"
	rain.amount = 36
	rain.lifetime = 0.75
	rain.preprocess = rain.lifetime
	rain.randomness = 0.35
	rain.local_coords = true
	rain.position = Vector3(0.0, sky_y + SKY_H * 0.42, wall_z - 0.06)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(SKY_W * 0.46, 0.06, 0.08)
	pm.direction = Vector3(0.04, -1.0, 0.0)
	pm.spread = 6.0
	pm.initial_velocity_min = 2.2
	pm.initial_velocity_max = 3.6
	pm.gravity = Vector3(0.0, -1.0, 0.0)
	pm.scale_min = 0.015
	pm.scale_max = 0.03
	rain.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.015, 0.14, 0.015)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_color = Color(0.75, 0.82, 0.92, 0.35)
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = sm
	rain.draw_pass_1 = streak
	rain.emitting = false
	parent.add_child(rain)
	return rain


static func _build_snow(parent: Node3D, wall_z: float, sky_y: float) -> GPUParticles3D:
	var snow := GPUParticles3D.new()
	snow.name = "WindowSnow"
	snow.amount = 28
	snow.lifetime = 3.4
	snow.local_coords = true
	snow.position = Vector3(0.0, sky_y + SKY_H * 0.4, wall_z - 0.08)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(SKY_W * 0.42, 0.08, 0.1)
	pm.direction = Vector3(0.15, -1.0, 0.0)
	pm.spread = 18.0
	pm.initial_velocity_min = 0.25
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0.0, -0.15, 0.0)
	snow.process_material = pm
	var flake := BoxMesh.new()
	flake.size = Vector3(0.04, 0.04, 0.02)
	flake.material = VoxelMat.make(Color8(236, 240, 245))
	snow.draw_pass_1 = flake
	snow.emitting = false
	parent.add_child(snow)
	return snow


static func _build_fog(parent: Node3D, wall_z: float, sky_y: float) -> MeshInstance3D:
	var fog := MeshInstance3D.new()
	fog.name = "WindowFog"
	fog.mesh = VoxelMat.get_box(Vector3(SKY_W, SKY_H, 0.04))
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.78, 0.8, 0.78, 0.45)
	fog.material_override = mat
	fog.position = Vector3(0.0, sky_y, wall_z - 0.1)
	fog.visible = false
	parent.add_child(fog)
	return fog


static func _build_window_frame(parent: Node3D, wall_z: float, sky_y: float,
		frame_mat: Material) -> void:
	var frame_thickness := 0.25
	var frame_depth := 0.5
	var f_left := MeshInstance3D.new()
	f_left.mesh = VoxelMat.get_box(Vector3(frame_thickness, SKY_H + frame_thickness, frame_depth))
	f_left.material_override = frame_mat
	f_left.position = Vector3(-SKY_W * 0.5 - frame_thickness * 0.5, sky_y, wall_z)
	parent.add_child(f_left)
	var f_right := MeshInstance3D.new()
	f_right.mesh = VoxelMat.get_box(Vector3(frame_thickness, SKY_H + frame_thickness, frame_depth))
	f_right.material_override = frame_mat
	f_right.position = Vector3(SKY_W * 0.5 + frame_thickness * 0.5, sky_y, wall_z)
	parent.add_child(f_right)
	var f_top := MeshInstance3D.new()
	f_top.mesh = VoxelMat.get_box(Vector3(SKY_W + frame_thickness * 2.0, frame_thickness, frame_depth))
	f_top.material_override = frame_mat
	f_top.position = Vector3(0.0, sky_y + SKY_H * 0.5 + frame_thickness * 0.5, wall_z)
	parent.add_child(f_top)
	var f_bottom := MeshInstance3D.new()
	f_bottom.mesh = VoxelMat.get_box(Vector3(SKY_W + frame_thickness * 2.0, frame_thickness * 1.5, frame_depth * 1.2))
	f_bottom.material_override = frame_mat
	f_bottom.position = Vector3(0.0, sky_y - SKY_H * 0.5 - frame_thickness * 0.75, wall_z + frame_depth * 0.05)
	parent.add_child(f_bottom)
	var m_vert := MeshInstance3D.new()
	m_vert.mesh = VoxelMat.get_box(Vector3(0.12, SKY_H, frame_depth * 0.7))
	m_vert.material_override = frame_mat
	m_vert.position = Vector3(0.0, sky_y, wall_z + 0.05)
	parent.add_child(m_vert)
	var m_horiz := MeshInstance3D.new()
	m_horiz.mesh = VoxelMat.get_box(Vector3(SKY_W, 0.12, frame_depth * 0.7))
	m_horiz.material_override = frame_mat
	m_horiz.position = Vector3(0.0, sky_y, wall_z + 0.05)
	parent.add_child(m_horiz)


static func _tint_forest(state: Dictionary) -> void:
	var tint: Color = state.get("season_tree", Color(1, 1, 1))
	for layer in state.get("parallax_layers", []):
		if layer == null or not is_instance_valid(layer):
			continue
		if not String(layer.name).begins_with("ParallaxForest"):
			continue
		for child in layer.get_children():
			var pillar := child as MeshInstance3D
			if pillar == null or not (pillar.material_override is ShaderMaterial):
				continue
			if not pillar.has_meta("_season_mat"):
				var dup: ShaderMaterial = (pillar.material_override as ShaderMaterial).duplicate()
				pillar.set_meta("_season_mat", dup)
				pillar.material_override = dup
			var live: ShaderMaterial = pillar.get_meta("_season_mat")
			var base: Color = pillar.get_meta("_season_base", Color(0.1, 0.18, 0.12))
			live.set_shader_parameter("albedo", Color(base.r * tint.r, base.g * tint.g, base.b * tint.b))


const WEATHERS: Array[String] = ["clear", "cloudy", "rain", "storm", "fog", "snow"]


static func normalize_weather(id: String) -> String:
	if id == "overcast":
		return "cloudy"
	if id in WEATHERS:
		return id
	return "clear"


static func weather_dim_for(id: String) -> float:
	match normalize_weather(id):
		"cloudy":
			return 0.84
		"rain":
			return 0.72
		"storm":
			return 0.58
		"fog":
			return 0.8
		"snow":
			return 0.78
		_:
			return 1.0


static func weather_rays_for(id: String) -> float:
	match normalize_weather(id):
		"clear":
			return 1.0
		"cloudy":
			return 0.22
		_:
			return 0.0


static func next_weather(cur: String) -> String:
	match normalize_weather(cur):
		"clear":
			return "cloudy"
		"cloudy":
			if randf() < 0.12:
				return "fog" if randf() < 0.5 else "snow"
			return "rain" if randf() < 0.5 else "clear"
		"rain":
			return "storm" if randf() < 0.3 else "cloudy"
		"storm":
			return "rain"
		_:
			return "cloudy"


static func advance_weather(state: Dictionary, dt: float, has_window: bool, pinned: String) -> void:
	if not has_window:
		state["weather"] = "clear"
		state["weather_target"] = "clear"
		state["weather_blend"] = 1.0
		state["weather_dim"] = 1.0
		state["weather_rays"] = 1.0
		state["after_rain"] = 0.0
		state["wind"] = 0.0
		state["rainbow"] = 0.0
		return
	var step: float = clampf(dt, 0.0, 2.0)
	var pin: String = pinned
	if pin == "" or pin == "auto":
		var hold: float = float(state.get("weather_hold", 0.0)) - step
		if hold <= 0.0:
			hold = randf_range(90.0, 180.0)
			var cur: String = normalize_weather(String(state.get("weather", "clear")))
			if String(state.get("weather_target", cur)) != cur and float(state.get("weather_blend", 1.0)) < 1.0:
				pass
			else:
				state["weather_from"] = cur
				state["weather_target"] = next_weather(cur)
				state["weather_blend"] = 0.0
		state["weather_hold"] = hold
	else:
		var want: String = normalize_weather(pin)
		if String(state.get("weather_target", "")) != want:
			state["weather_from"] = normalize_weather(String(state.get("weather", "clear")))
			state["weather_target"] = want
			state["weather_blend"] = 0.0
	var blend: float = float(state.get("weather_blend", 1.0)) + step / 75.0
	var target: String = normalize_weather(String(state.get("weather_target", "clear")))
	if blend >= 1.0:
		var prev: String = normalize_weather(String(state.get("weather", target)))
		if (prev == "rain" or prev == "storm") and target == "clear":
			state["after_rain"] = 48.0
		state["weather"] = target
		blend = 1.0
	state["weather_blend"] = blend
	var shown: String = target if blend >= 1.0 else normalize_weather(String(state.get("weather", "clear")))
	var from_dim: float = weather_dim_for(String(state.get("weather_from", shown)))
	var to_dim: float = weather_dim_for(target)
	var dim: float = lerpf(from_dim, to_dim, clampf(blend, 0.0, 1.0))
	var after: float = maxf(0.0, float(state.get("after_rain", 0.0)) - step)
	state["after_rain"] = after
	if after > 0.0:
		dim = minf(1.15, dim * 1.12)
	var clock: float = float(state.get("room_clock", 0.0))
	var cloud: float = 0.0
	if shown == "clear" and after <= 0.0:
		var wave: float = 0.5 + 0.5 * sin(clock * 0.05)
		cloud = smoothstep(0.78, 0.96, wave)
		dim *= 1.0 - cloud * 0.2
	state["passing_cloud"] = cloud
	var rays: float = lerpf(weather_rays_for(String(state.get("weather_from", shown))), weather_rays_for(target), clampf(blend, 0.0, 1.0))
	if after > 0.0:
		rays = 1.0
	rays *= 1.0 - cloud * 0.85
	state["weather_dim"] = dim
	state["weather_rays"] = rays
	var wind: float = 0.0
	if shown == "storm":
		wind = 0.55
	elif shown == "rain":
		wind = 0.28
	elif cloud > 0.2:
		wind = 0.12
	state["wind"] = wind
	var sun_low: float = float(state.get("sun_low", 0.0))
	state["rainbow"] = 1.0 if after > 18.0 and after < 46.0 and sun_low > 0.35 else 0.0
	state["weather"] = shown


static func tick_window(state: Dictionary, ln: Dictionary, room_time: float,
		sky_col: Color) -> Color:
	if state.is_empty():
		return sky_col
	var prev_t: float = float(state.get("_room_clock", room_time))
	var step_dt: float = clampf(room_time - prev_t, 0.0, 1.5)
	state["_room_clock"] = room_time
	state["room_clock"] = room_time
	var has_window: bool = bool(state.get("has_window", true))
	var pinned: String = String(state.get("pinned_weather", "auto"))
	advance_weather(state, step_dt, has_window, pinned)
	var dl: float = ln["dl"]
	var dp: float = ln["dp"]
	var weather: String = String(state.get("weather", "clear"))
	var out: Color = sky_col
	var gloom: float = 1.0 - float(state.get("weather_dim", 1.0))
	if gloom > 0.01:
		out = out.lerp(Color8(150, 160, 172), clampf(gloom, 0.0, 0.7))
	if weather == "storm":
		var flash: float = float(state.get("flash", 0.0))
		if flash <= 0.0 and randf() < 0.004:
			flash = 0.18
		flash = maxf(0.0, flash - 0.05)
		state["flash"] = flash
		out = out.lerp(Color8(210, 216, 230), flash)

	_tint_forest(state)
	var sky_mat = state.get("sky_mat")
	if sky_mat != null:
		sky_mat.set_shader_parameter("albedo", out)

	var show_stars: bool = dl < 0.30
	for star in state.get("stars", []):
		if is_instance_valid(star):
			star.visible = show_stars
			if show_stars:
				var sp: float = star.position.x * 12.3 + star.position.y * 7.9
				var sc: float = 0.65 + 0.35 * sin(room_time * 3.5 + sp)
				star.scale = Vector3(sc, sc, sc)

	for layer in state.get("parallax_layers", []):
		if not is_instance_valid(layer):
			continue
		var drift: float = float(layer.get_meta("drift_scale", 0.012))
		layer.position.x = sin(room_time * 0.18 + drift * 40.0) * drift * 3.5
		if String(layer.name).begins_with("ParallaxClouds"):
			for puff in layer.get_children():
				if not is_instance_valid(puff):
					continue
				var base_x: float = float(puff.get_meta("base_x", puff.position.x))
				var speed: float = float(puff.get_meta("drift_speed", 0.15))
				puff.position.x = base_x + sin(room_time * speed) * 0.55

	var moon = state.get("moon")
	if moon != null and is_instance_valid(moon):
		moon.visible = dl < 0.32
		if moon.visible:
			moon.position.x = sin(dp * TAU) * SKY_W * 0.20
			var moon_phase: float = fposmod(Time.get_unix_time_from_system() / 86400.0 / 29.53, 1.0)
			var illum: float = 1.0 - absf(moon_phase - 0.5) * 2.0
			moon.scale = Vector3(lerpf(0.18, 1.0, illum), 1.0, 1.0)

	var show_city: bool = dl < 0.38
	for dot in state.get("city_lights", []):
		if not is_instance_valid(dot):
			continue
		var ph: float = float(dot.get_meta("phase", 0.0))
		var tw: float = 0.55 + 0.45 * sin(room_time * 0.35 + ph)
		dot.visible = show_city and tw > 0.62
		if dot.visible:
			dot.scale = Vector3(tw, tw * 1.25, tw)

	var rain = state.get("rain")
	if rain != null and is_instance_valid(rain):
		var want_rain: bool = (weather == "rain" or weather == "storm") and dl > 0.08
		rain.emitting = want_rain
		rain.visible = want_rain
	var snow = state.get("snow")
	if snow != null and is_instance_valid(snow):
		var want_snow: bool = weather == "snow"
		snow.emitting = want_snow
		snow.visible = want_snow
	var fog = state.get("fog")
	if fog != null and is_instance_valid(fog):
		fog.visible = weather == "fog"
	var want_beads: bool = weather == "rain" or weather == "storm"
	for bead in state.get("beads", []):
		if is_instance_valid(bead):
			bead.visible = want_beads
	_show_rainbow(state)

	return out


static func _show_rainbow(state: Dictionary) -> void:
	var want: bool = float(state.get("rainbow", 0.0)) > 0.5
	var arcs: Array = state.get("rainbow_arcs", [])
	if arcs.is_empty() and want:
		var host: Node = null
		var layers: Array = state.get("parallax_layers", [])
		if not layers.is_empty() and is_instance_valid(layers[0]):
			host = (layers[0] as Node).get_parent()
		if host == null:
			return
		var colors: Array[Color] = [
			Color(0.85, 0.25, 0.25, 0.35),
			Color(0.9, 0.65, 0.2, 0.3),
			Color(0.85, 0.85, 0.35, 0.28),
			Color(0.3, 0.7, 0.4, 0.28),
			Color(0.35, 0.45, 0.85, 0.3),
		]
		for i in colors.size():
			var band := MeshInstance3D.new()
			band.mesh = VoxelMat.get_box(Vector3(1.6 - float(i) * 0.12, 0.04, 0.02))
			band.material_override = VoxelMat.make(colors[i]).duplicate()
			band.position = Vector3(0.4, 1.2 + float(i) * 0.06, 0.0)
			host.add_child(band)
			arcs.append(band)
		state["rainbow_arcs"] = arcs
	for band in arcs:
		if is_instance_valid(band):
			band.visible = want


static func tick_room_lights(spill: OmniLight3D, wall_bounce: OmniLight3D,
		side_light: OmniLight3D, desk_rim: SpotLight3D, window_glow: OmniLight3D,
		ln: Dictionary, fixture_color: Color, fixture_energy: float,
		tank_lights_on: bool, desk_y: float, haze_base: Color,
		darkness: float = 0.0) -> void:
	# `darkness` is TankConfig.room_darkness. Ambient room fill is crushed by
	# it; light thrown BY the tank is only trimmed, so a lit tank still glows
	# onto its surroundings instead of looking pasted into a black void.
	var dl: float = ln["dl"]
	var deep_night: float = ln["deep_night"]
	var sunset: float = ln["sunset_hour"]
	var night_on: float = deep_night * (1.0 if tank_lights_on else 0.12)

	if spill != null and is_instance_valid(spill):
		var day_spill: float = 0.28 + dl * 0.32
		var night_spill: float = fixture_energy * 3.4
		var spill_e: float = lerpf(day_spill, night_spill, night_on)
		spill.light_energy = LightingRig.tank_spill(spill_e, darkness)
		var day_col: Color = Color(1.0, 0.96, 0.88)
		var night_col: Color = fixture_color.lerp(Color(0.82, 0.90, 1.0), 0.12)
		spill.light_color = day_col.lerp(night_col, night_on)
		spill.position.y = desk_y + 0.08 + night_on * 0.55

	if wall_bounce != null and is_instance_valid(wall_bounce):
		var bounce_day: float = 0.14 + dl * 0.16 + sunset * 0.22
		var bounce_night: float = fixture_energy * 2.8 * night_on
		wall_bounce.light_energy = LightingRig.room_fill(bounce_day, darkness) \
			+ LightingRig.tank_spill(bounce_night, darkness)
		wall_bounce.light_color = fixture_color.lerp(Color(1.0, 0.88, 0.72), 1.0 - night_on * 0.72)

	if side_light != null and is_instance_valid(side_light):
		# Dimmer side fill — room must stay below tank mid-water (#18, #27).
		var side_e: float = 0.06 + dl * 0.08 + sunset * 0.08
		side_light.light_energy = LightingRig.room_fill(
			side_e * lerpf(1.0, 0.10, deep_night), darkness)

	if desk_rim != null and is_instance_valid(desk_rim):
		desk_rim.light_color = fixture_color.lerp(Color(1.0, 0.95, 0.88), 0.25)
		var rim_day: float = 0.04 + dl * 0.06
		var rim_night: float = fixture_energy * 1.9 * night_on
		desk_rim.light_energy = LightingRig.tank_spill(
			lerpf(rim_day, rim_night, night_on), darkness)

	if window_glow != null and is_instance_valid(window_glow):
		var moon_rim: float = clampf((0.24 - dl) / 0.24, 0.0, 1.0) * deep_night
		window_glow.light_color = Color(0.58, 0.70, 0.94).lerp(
			fixture_color, night_on * 0.28)
		window_glow.light_energy = LightingRig.tank_spill(
			fixture_energy * 0.55 * night_on, darkness) \
			+ LightingRig.room_fill(moon_rim * 0.48, darkness)
		if deep_night > 0.45 and not tank_lights_on:
			window_glow.light_color = Color(1.0, 0.64, 0.30)
			window_glow.light_energy = maxf(LightingRig.room_fill(0.22, darkness),
				window_glow.light_energy)
	if side_light != null and is_instance_valid(side_light) and deep_night > 0.45 and not tank_lights_on:
		side_light.light_color = Color(1.0, 0.78, 0.48)
		side_light.light_energy = maxf(LightingRig.room_fill(0.14, darkness),
			side_light.light_energy)

	# Subtle haze tint toward fixture — keep it gentle so walls don't flood green.
	var haze_day: Color = haze_base
	var haze_night: Color = haze_base.lerp(fixture_color, 0.38)
	var haze_mix: float = clampf(night_on * 0.42, 0.0, 0.42)
	VoxelMat.update_room_haze(haze_day.lerp(haze_night, haze_mix))
