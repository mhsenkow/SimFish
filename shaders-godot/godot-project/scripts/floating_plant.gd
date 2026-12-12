# Floating surface plant (Floaters v2).
#
# Per-clump ecology: vitality, budding, turions, grazing API, shade radius,
# root biofilm, flowering, and ten morphs. Lives in World._floaters — not
# rooted Plant instances.

extends Node3D
class_name FloatingPlant

const MORPHS: Array[String] = [
	"duckweed", "frogbit", "salvinia", "water_lettuce", "red_root",
	"azolla", "water_hyacinth", "water_spangle", "lily_pad", "riccia",
]

# Per-morph simulation/render flags consumed by World pearling + ecology.
const MORPH_META: Dictionary = {
	"riccia": {"heavy_pearler": true},
}

enum BudStage { NONE, SWELL, DETACH }
enum FlowerStage { NONE, BUD, OPEN }

const STATE_VERSION: int = 2

# ---- Genome (FloaterGenome schema) ----
var morph: String = "duckweed"
var leaf_size: float = 0.3
var leaf_count: int = 4
var root_length: float = 0.4
# PA-B10 floater slice — morph honesty (FloaterGenome; not Plant).
var root_habit: String = FloaterGenome.ROOT_SINGLE
var division_mode: String = FloaterGenome.DIV_POUCH_BUD
var base_color: Color = Color8(70, 130, 60)
var tip_color: Color = Color8(120, 180, 90)
var spread_rate: float = 1.0
var redroot_response: float = 0.0
var palatability: float = 0.82
var root_biofilm_rate: float = 0.018
var shade_radius: float = 0.35
var co2_independence: float = 0.85
var nitrogen_fixer: float = 0.0
var temp_min: float = 0.38
var temp_max: float = 0.78
var generation: int = 0
var parent_lineage: String = "Founders"
var species_id: String = ""
var plant_name: String = ""
var quilted: bool = false
var wavy: bool = false
var underside_tone: Variant = null
var spin_rate: float = 0.0

# ---- Per-clump runtime ----
var id: String = ""
var vitality: float = 1.0
var age_s: float = 0.0
var root_biofilm: float = 0.0
var root_length_current: float = 0.4
var bud_timer: float = 0.0
var bud_stage: int = BudStage.NONE
var turion_buried: bool = false
var turion_age_s: float = 0.0
var flower_stage: int = FlowerStage.NONE
var linked_parent_id: String = ""
var tether_timer: float = 0.0
var chain_siblings: int = 0
var _pending_bud: Dictionary = {}
var _low_light_ticks: int = 0
var _turion_recovery_ticks: int = 0
var _neighbor_density: float = 0.0
var _decay_sink: float = 0.0
var _visual_dirty: bool = true
var _light_response_t: float = 0.0
var _light_exposure_avg: float = 0.5
var _roots_lod_hidden: bool = false
var _view_lod_hidden: bool = false
var _lod_tick: int = 0
# VISUAL_TRUTH #287 — stable colony layout per clump (not per rebuild).
var _clump_seed: int = 0
const VIEW_LOD_DIST_SQ: float = 28.0 * 28.0
const VIEW_LOD_MIN_DENSITY: float = 0.45

# PERFORMANCE_REALTIME #70 — reuse morph shells instead of rebuilding voxels.
static var _morph_shell_cache: Dictionary = {}
static var _morph_shell_order: Array[String] = []
const MORPH_SHELL_CACHE_LIMIT: int = 64
# Morphs whose roots are a long feathered curtain (shaders/floater_roots.gdshader)
# rather than a few stubs. Prefer `root_habit == curtain` at runtime; this list
# remains a morph fallback for older saves before enrich.
const CURTAIN_MORPHS: Array[String] = ["frogbit", "water_lettuce", "water_hyacinth", "red_root"]
static var _root_curtain_mat: ShaderMaterial = null


func uses_curtain_roots() -> bool:
	return root_habit == FloaterGenome.ROOT_CURTAIN or morph in CURTAIN_MORPHS


static func shutdown_static_caches() -> void:
	_morph_shell_cache.clear()
	_morph_shell_order.clear()
	_root_curtain_mat = null


static func morph_metadata(morph_name: String) -> Dictionary:
	var meta: Variant = MORPH_META.get(morph_name, {})
	return meta if meta is Dictionary else {}


static func morph_is_heavy_pearler(morph_name: String) -> bool:
	return bool(morph_metadata(morph_name).get("heavy_pearler", false))


func is_heavy_pearler() -> bool:
	return morph_is_heavy_pearler(morph)


func init_genome(g: Dictionary) -> void:
	var e: Dictionary = FloaterGenome.enrich(g)
	FloaterGenome.apply_to_floater(self, e)
	if morph == "red_root" and redroot_response < 0.5:
		redroot_response = 1.0
		root_length = clampf(maxf(root_length, 0.6), 0.1, 1.4)
	if morph in ["frogbit", "water_lettuce", "water_hyacinth"]:
		spin_rate = randf_range(0.15, 0.45)
	if morph == "lily_pad":
		base_color = Color8(92, 148, 72)
		tip_color = Color8(118, 178, 88)
		underside_tone = Color8(186, 52, 44)
		spin_rate = randf_range(0.06, 0.18)
	if morph == "riccia":
		base_color = Color8(118, 214, 62)
		tip_color = Color8(168, 248, 98)
		leaf_size = minf(leaf_size, 0.26)
		co2_independence = maxf(co2_independence, 0.92)
	root_length_current = root_length
	vitality = float(e.get("vitality_max", 1.0))
	age_s = float(g.get("age_s", 0.0))
	if g.has("vitality"):
		vitality = clampf(float(g.vitality), 0.0, 1.0)
	if g.has("root_biofilm"):
		root_biofilm = clampf(float(g.root_biofilm), 0.0, 1.0)
	if g.has("light_exposure_avg"):
		var saved_light: float = float(g.light_exposure_avg)
		_light_exposure_avg = clampf(saved_light, 0.0, 1.0) \
			if is_finite(saved_light) else 0.5
	if g.has("root_length_current"):
		root_length_current = float(g.root_length_current)
	if g.has("bud_stage"):
		bud_stage = int(g.bud_stage)
	if g.has("flower_stage"):
		flower_stage = int(g.flower_stage)
	if g.has("turion_buried"):
		turion_buried = bool(g.turion_buried)
	if g.has("linked_parent_id"):
		linked_parent_id = String(g.linked_parent_id)
	if g.has("generation"):
		generation = int(g.generation)
	if id == "":
		id = "%d_%d" % [Time.get_ticks_msec(), randi()]
	_clump_seed = _seed_from_id(id)
	_build()
	apply_render_flags()


func get_genome() -> Dictionary:
	return FloaterGenome.from_floater(self)


# Per-clump sim step (10 Hz from World._floater_growth_step).
func tick(dt: float, world: Node, sim: Node) -> void:
	var clock_light: float = SimGate.daylight(sim, 1.0)
	var dl: float = SimGate.irradiance(sim, 1.0)
	if is_instance_valid(world):
		var sample_pos: Vector3 = global_position if is_inside_tree() else position
		dl = SimGate.irradiance_at(world, sample_pos, dl)
	dl = clampf(dl, 0.0, 1.0)
	# Root pigmentation acclimates to exposure; a brief dimming or sunset
	# should not instantly erase red roots or flash between two leaf colors.
	_light_exposure_avg = lerpf(_light_exposure_avg, dl,
		1.0 - exp(-maxf(0.0, dt) / 45.0))
	var warmth: float = 0.55
	if world != null and world.has_method("surface_warmth_at"):
		warmth = float(world.surface_warmth_at(global_position))
	elif world != null:
		warmth = PlantEcology.warmth_at(world, global_position, warmth)
	if turion_buried:
		visible = false
		turion_age_s += dt
		# Dormant turions wait out a bad spell; they resurface when light returns.
		if dl > 0.45 and warmth >= temp_min - 0.04:
			_turion_recovery_ticks += 1
		else:
			_turion_recovery_ticks = maxi(0, _turion_recovery_ticks - 2)
		if _turion_recovery_ticks > 12:
			turion_buried = false
			turion_age_s = 0.0
			visible = true
			vitality = maxf(vitality, 0.5)
			_turion_recovery_ticks = 0
			_low_light_ticks = 0
			_visual_dirty = true
			_update_root_lod()
			# Resurface beside the dormant spot — not stacked on the same voxel.
			position.x += randf_range(-0.35, 0.35)
			position.z += randf_range(-0.35, 0.35)
			if world != null and world.has_method("clamp_xz_in_tank"):
				var surface_y: float = float(world.call("floater_surface_y")) \
					if world.has_method("floater_surface_y") \
					else float(world.get("WATER_HEIGHT")) + 0.045
				var xz: Vector2 = world.clamp_xz_in_tank(
					position.x, position.z, 0.35, surface_y)
				position.x = xz.x
				position.z = xz.y
		elif turion_age_s > 90.0:
			# Long-buried turions dissolve — keeps invisible clumps from piling up.
			vitality = 0.0
		return
	age_s += dt
	var nutrients: float = 0.6
	var nitrate: float = 0.5
	if sim != null:
		if sim.get("water_chemistry") != null:
			nitrate = clampf(float(sim.water_chemistry.nitrate), 0.0, 3.0) / 3.0
		# Nutrient supply: floaters draw dissolved nitrate (which they strip)
		# plus a little from a bloom, over a healthy floor. Previously this was
		# driven purely by bloom_intensity, so once plants/grazers suppressed
		# the bloom the floaters slowly starved + collapsed — keep a floor so a
		# clean, well-lit tank still supports a stable surface mat.
		nutrients = 0.5 + 0.25 * nitrate \
			+ 0.25 * clampf(float(sim.get("bloom_intensity")), 0.0, 1.0)
	# Temperature dieback (#18) — only when meaningfully out of range.
	if warmth < temp_min:
		vitality -= dt * 0.035 * (temp_min - warmth) / maxf(0.06, temp_min)
	elif warmth > temp_max:
		vitality -= dt * 0.035 * (warmth - temp_max) / maxf(0.06, 1.0 - temp_max)
	# Light + nutrients drive vitality (#11). Gain is strong enough that a
	# decently-lit floater nets positive across a day; baseline respiration is
	# gentle so a single dark night doesn't crash a healthy mat.
	var light_gain: float = dl * nutrients * (0.5 + co2_independence * 0.5)
	vitality += dt * (light_gain * 0.085 - 0.009)
	# Self-shading (#16) — deeply stacked floaters slow each other, but crowding
	# only NUDGES vitality down (it shouldn't spiral a clump to death + cull at
	# the glass edge where they pile up).
	if _neighbor_density > 0.55:
		vitality -= dt * (_neighbor_density - 0.55) * 0.04
	vitality = clampf(vitality, 0.0, 1.0)
	if not is_finite(vitality):
		vitality = 0.0
	# Root plasticity (#19)
	var root_target: float = lerpf(root_length * 0.6, root_length * 1.25, 1.0 - nitrate)
	root_length_current = lerpf(root_length_current, root_target, dt * 0.12)
	# Root biofilm (#33)
	root_biofilm = clampf(root_biofilm + root_biofilm_rate * dt * (0.4 + nitrate * 0.6), 0.0, 1.0)
	# Budding (#12-13)
	_tick_budding(dt, dl, nutrients)
	# Turion sink (#14) — requires SUSTAINED low light + cold, not a single
	# dark frame, so turions only form after a real adverse spell. Recovers
	# twice as fast as it accrues so a brief cloudy patch doesn't sink the mat.
	if dl < 0.2 and warmth < temp_min + 0.05 and vitality < 0.35:
		_low_light_ticks += 1
	else:
		_low_light_ticks = maxi(0, _low_light_ticks - 2)
	if _low_light_ticks > 18 and not turion_buried:  # ~54s sustained adverse spell
		_request_turion(world)
		_low_light_ticks = 0
	# Flowering (#42)
	_tick_flowering(clock_light)
	# Decay visual (#49) — surface_sink() applies the dip at drift time; don't
	# also mutate position.y here or the transform can desync + go non-finite.
	if vitality < 0.25:
		_decay_sink = lerpf(_decay_sink, 0.02, dt * 2.0)
		rotation.x = lerpf(rotation.x, 0.25, dt)
	else:
		_decay_sink = lerpf(_decay_sink, 0.0, dt * 3.0)
	if not rotation.is_finite():
		rotation = Vector3.ZERO
	if age_s < 120.0:
		var grow: float = clampf(lerpf(0.88, 1.0, age_s / 120.0), 0.5, 1.0)
		scale = Vector3.ONE * grow
	elif not scale.is_finite() or scale.x < 0.01:
		scale = Vector3.ONE
	_apply_vitality_visual(dl, world)
	_lod_tick += 1
	if transform.is_finite() and _lod_tick % 10 == 0:
		_update_view_lod()
		_update_mat_lod()
	# REAL_TANK_FIDELITY #59 — roots sway on the flow field independently of leaves.
	if world != null:
		var flow: Vector3 = PlantEcology.flow_at(world, global_position + Vector3(0, -0.4, 0))
		for child in get_children():
			if child is MeshInstance3D and bool(child.get_meta("root_curtain", false)):
				# The curtain sways in its vertex shader; the flow only leans it.
				child.rotation.x = lerpf(child.rotation.x, flow.z * 0.22, 0.2)
				child.rotation.z = lerpf(child.rotation.z, flow.x * 0.22, 0.2)
			elif child is MeshInstance3D and bool(child.get_meta("root_sway", false)):
				var ph: float = float(child.get_meta("root_phase", 0.0))
				child.rotation.x = sin(age_s * 1.1 + ph) * 0.12 + flow.z * 0.35
				child.rotation.z = cos(age_s * 0.9 + ph) * 0.10 + flow.x * 0.35
	_light_response_t += dt
	if _visual_dirty or _light_response_t >= 6.0:
		_light_response_t = 0.0
		tick_light_response(_light_exposure_avg, world)
	# Allelopathy at root tips (#25)
	if world != null and sim != null and sim.get("substrate") != null and root_length_current > 0.2:
		var tips: Array = root_world_positions()
		for tp in tips:
			sim.substrate.add_allelochemical_at(tp, dt * 0.015)


func set_neighbor_density(d: float) -> void:
	_neighbor_density = clampf(d, 0.0, 1.0)
	_update_root_lod()
	if transform.is_finite():
		_update_mat_lod()


func is_surface_active() -> bool:
	return not turion_buried and vitality > 0.02


func _update_view_lod() -> void:
	if not is_inside_tree():
		return
	if not global_position.is_finite() or not transform.is_finite():
		return
	if DisplayServer.get_name() == "headless":
		return
	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var cam: Camera3D = vp.get_camera_3d()
	if cam == null or not cam.global_position.is_finite():
		return
	var hide_leaves: bool = global_position.distance_squared_to(cam.global_position) > VIEW_LOD_DIST_SQ \
		and _neighbor_density >= VIEW_LOD_MIN_DENSITY
	if hide_leaves == _view_lod_hidden:
		return
	_view_lod_hidden = hide_leaves
	for c in get_children():
		if c is MeshInstance3D and String(c.name).begins_with("leaf"):
			(c as MeshInstance3D).visible = not hide_leaves


func _update_mat_lod() -> void:
	if not transform.is_finite():
		return
	# Dense duckweed/azolla mats: one leaf voxel per clump is enough; extras
	# only cost draw calls and cast ugly substrate shadows.
	if morph not in ["duckweed", "azolla", "riccia"]:
		return
	if DisplayServer.get_name() == "headless":
		return
	var compact: bool = _neighbor_density > 0.55
	var leaf_i: int = 0
	var max_compact_leaves: int = 2 if morph in ["duckweed", "azolla", "riccia"] else 3
	for c in get_children():
		if not (c is MeshInstance3D):
			continue
		var mi: MeshInstance3D = c
		var nm: String = String(mi.name)
		if nm.begins_with("leaf"):
			var leaf_visible: bool = not _view_lod_hidden \
				and (not compact or leaf_i < max_compact_leaves)
			mi.visible = leaf_visible
			leaf_i += 1
		elif nm == "meniscus":
			mi.visible = not compact and not _view_lod_hidden


func ensure_finite_transform() -> void:
	if not is_finite(vitality):
		vitality = 0.0
	if not is_finite(_decay_sink):
		_decay_sink = 0.0
	else:
		_decay_sink = clampf(_decay_sink, 0.0, 0.05)
	if not position.is_finite():
		position = Vector3.ZERO
	if not scale.is_finite() or scale.x < 0.01 or scale.x > 4.0:
		scale = Vector3.ONE
	if not rotation.is_finite():
		rotation = Vector3.ZERO
	if not transform.is_finite():
		transform = Transform3D.IDENTITY


func apply_render_flags() -> void:
	for c in get_children():
		if c is MeshInstance3D:
			_configure_mesh_instance(c as MeshInstance3D)


func _configure_mesh_instance(mi: MeshInstance3D) -> void:
	# Tiny surface voxels should not cast tank-scale shadow maps onto the substrate.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# Draw above the translucent water volume so leaves don't z-fight inside it.
	mi.sorting_offset = 2.0
	if mi.material_override is ShaderMaterial:
		(mi.material_override as ShaderMaterial).render_priority = 1


func _update_root_lod() -> void:
	if not is_finite(position.x) or not is_finite(position.z):
		return
	# Dense mats + tiny morphs don't need hanging root columns — they read as
	# white pillars and cost a draw call each. Rhizoid-free morphs skip entirely.
	var hide_roots: bool = turion_buried or root_habit == FloaterGenome.ROOT_NONE
	if not hide_roots:
		if root_habit == FloaterGenome.ROOT_SINGLE:
			hide_roots = _neighbor_density > 0.12
		elif uses_curtain_roots():
			hide_roots = false
		else:
			# false_root_leaf — keep readable unless the mat is packed.
			hide_roots = _neighbor_density > 0.42
	if hide_roots == _roots_lod_hidden:
		return
	_roots_lod_hidden = hide_roots
	# Headless soaks toggle visibility thousands of times/sec — skip mesh IO.
	if DisplayServer.get_name() == "headless":
		return
	for c in get_children():
		if c is MeshInstance3D and (String(c.name).begins_with("root") \
				or String(c.name).begins_with("false_root")):
			(c as MeshInstance3D).visible = not hide_roots


func _tick_budding(dt: float, dl: float, nutrients: float) -> void:
	if bud_stage == BudStage.DETACH:
		return
	if vitality < 0.45 or dl < 0.3 or _neighbor_density > 0.42:
		return
	bud_timer += dt
	match bud_stage:
		BudStage.NONE:
			# Per-cycle roll — do NOT scale by dt. World passes dt=FLOATER_GROWTH_INTERVAL
			# (3s), so `dt * spread * nutrients` would exceed 1.0 and budding became
			# guaranteed every ~9s regardless of conditions.
			if bud_timer > 12.0 / spread_rate:
				var crowd: float = clampf(_neighbor_density / 0.42, 0.0, 1.0)
				var chance: float = clampf(
					0.045 * spread_rate * nutrients * dl * (1.0 - crowd * 0.85),
					0.0, 0.22)
				if randf() < chance:
					bud_stage = BudStage.SWELL
					bud_timer = 0.0
					_visual_dirty = true
				else:
					bud_timer = 12.0 / spread_rate * 0.55
		BudStage.SWELL:
			if bud_timer > 2.5:
				bud_stage = BudStage.DETACH
				var offset: Vector3 = _division_detach_offset()
				_pending_bud = {
					"genome": get_genome(),
					"offset": offset,
					"parent_id": id,
					"chain": mini(chain_siblings + 1, 3),
					"division_mode": division_mode,
				}
				bud_timer = 0.0
				bud_stage = BudStage.NONE


func _division_detach_offset() -> Vector3:
	# Morph-true detach placement (A13 #2 / I42.d). World still consumes via
	# consume_pending_bud — only the offset rules change.
	var ang: float = randf() * TAU
	var r: float = leaf_size * 1.05
	match division_mode:
		FloaterGenome.DIV_POUCH_BUD:
			# Lateral pouch — prefer a side lobe, short stipe.
			ang = (0.0 if randf() < 0.5 else PI) + randf_range(-0.35, 0.35)
			r = leaf_size * 0.72
		FloaterGenome.DIV_RHIZOME_FRAGMENT:
			# Along the rhizome axis (Salvinia pairs run in ±Z).
			ang = (PI * 0.5 if randf() < 0.5 else -PI * 0.5) + randf_range(-0.2, 0.2)
			r = leaf_size * 1.15
		FloaterGenome.DIV_THALLUS_FORK:
			# Dichotomous fork angles.
			ang = (PI * 0.28 if randf() < 0.5 else -PI * 0.28) + randf_range(-0.12, 0.12)
			r = leaf_size * 0.88
		FloaterGenome.DIV_RIM_OFFSET:
			r = leaf_size * 1.22
		_:
			pass
	return Vector3(cos(ang) * r, 0.0, sin(ang) * r)


func consume_pending_bud() -> Dictionary:
	var out: Dictionary = _pending_bud.duplicate(true)
	_pending_bud.clear()
	return out


func has_pending_bud() -> bool:
	return not _pending_bud.is_empty()


func _request_turion(world: Node) -> void:
	turion_buried = true
	turion_age_s = 0.0
	visible = false
	_update_root_lod()
	if world == null:
		return
	var sim: Node = world.get("sim")
	if sim != null and sim.get("substrate") != null:
		sim.substrate.add_seed_bank_at(global_position + Vector3(0, -0.5, 0), 0.4)


func _tick_flowering(dl: float) -> void:
	if morph not in ["frogbit", "water_lettuce", "water_hyacinth"]:
		return
	if vitality > 0.7 and dl > 0.65:
		if flower_stage == FlowerStage.NONE and randf() < 0.002:
			flower_stage = FlowerStage.BUD
			_visual_dirty = true
		elif flower_stage == FlowerStage.BUD and randf() < 0.004:
			flower_stage = FlowerStage.OPEN
			_visual_dirty = true
	elif dl < 0.2:
		flower_stage = FlowerStage.NONE


func _set_foliage_albedo(mi: MeshInstance3D, col: Color, sss: float = -1.0) -> void:
	var mat: ShaderMaterial = mi.material_override as ShaderMaterial
	if mat == null:
		mat = VoxelMat.make_foliage(col)
		mi.material_override = mat
	else:
		mat.set_shader_parameter("albedo", col)
	if sss >= 0.0:
		mat.set_shader_parameter("sss_strength", sss)


func tick_light_response(daylight: float, world: Node = null) -> void:
	# Tannin tint (#28)
	var tannin: float = 0.0
	if world != null and world.get("tannins") != null:
		tannin = clampf(float(world.tannins), 0.0, 1.0)
	var leaf_tint: Color = base_color.lerp(Color8(45, 75, 55), tannin * 0.35)
	for c in get_children():
		if c is MeshInstance3D and String(c.name).begins_with("leaf"):
			var mi: MeshInstance3D = c
			var col: Color = leaf_tint
			if morph == "azolla":
				col = Color8(78, 150, 62).lerp(Color8(186, 48, 42), clampf(daylight, 0.0, 1.0))
			var month_now: int = int(Time.get_datetime_dict_from_system().get("month", 6))
			var season: float = sin((float(month_now) - 1.0) / 12.0 * TAU)
			if season < -0.35:
				col = col.lerp(Color8(176, 72, 40), clampf(-season, 0.0, 1.0) * 0.55)
			elif season > 0.35:
				col = col.lightened(0.16)
			elif redroot_response > 0.0 and String(c.name).begins_with("root"):
				var redness: float = clampf(redroot_response * daylight, 0.0, 1.0)
				col = base_color.darkened(0.35).lerp(Color(0.78, 0.28, 0.30), redness * 0.85)
			else:
				col = _edge_center_color(mi.position, leaf_tint)
			_set_foliage_albedo(mi, col)
		elif c is MeshInstance3D and String(c.name).begins_with("root") \
				and not c.has_meta("root_curtain"):
			var mi2: MeshInstance3D = c
			var redness2: float = clampf(redroot_response * daylight, 0.0, 1.0) if redroot_response > 0.0 else 0.0
			var root_col: Color = base_color.darkened(0.35).lerp(Color(0.78, 0.28, 0.30), redness2 * 0.85)
			_set_foliage_albedo(mi2, root_col, 0.35)


func _edge_center_color(local_pos: Vector3, base: Color) -> Color:
	# Seasonal edge bronze (#50) — center bronze, edge green
	var edge: float = clampf(local_pos.length() / maxf(leaf_size, 0.1), 0.0, 1.0)
	var bronze: Color = tip_color.lerp(Color8(140, 95, 45), 0.55)
	return bronze.lerp(base, edge * (1.0 - _neighbor_density * 0.5))


func _apply_vitality_visual(dl: float, _world: Node) -> void:
	if not _visual_dirty and vitality > 0.25:
		return
	_visual_dirty = false
	var health: float = clampf(vitality, 0.0, 1.0)
	var brown: Color = Color8(95, 70, 40)
	var tint: Color = base_color.lerp(brown, (1.0 - health) * 0.65)
	var age_frac: float = clampf(age_s / 120.0, 0.0, 1.0)
	var s: float = clampf(lerpf(0.75, 1.0, health) * lerpf(0.88, 1.0, age_frac), 0.5, 1.0)
	scale = Vector3.ONE * s
	if _visual_dirty or vitality < 0.3:
		_recolor_leaves(tint, dl)


func _recolor_leaves(tint: Color, _dl: float) -> void:
	for c in get_children():
		if c is MeshInstance3D and String(c.name).begins_with("leaf"):
			_set_foliage_albedo(c as MeshInstance3D, _edge_center_color(c.position, tint))


# ---- Interaction API ----

func nibble(amount: int) -> int:
	if turion_buried or vitality <= 0.05:
		return 0
	var pal: float = graze_palatability()
	if randf() > pal:
		return 0
	var taken: int = mini(amount, maxi(1, int(leaf_count * vitality)))
	vitality -= float(taken) * 0.08
	leaf_count = maxi(1, leaf_count - taken)
	if vitality < 0.08 or leaf_count <= 0:
		vitality = 0.0
	_visual_dirty = true
	return taken


func biomass() -> float:
	return float(leaf_count) * leaf_size * vitality


# Holistic #141 — same budget the ecology adapter and tank totals use.
func ecology_biomass() -> float:
	return biomass()


func ecology_nutrient_demand() -> float:
	return clampf(0.22 * vitality * (1.0 + nitrogen_fixer * 0.35), 0.02, 1.0)


func ecology_graze(amount: int) -> int:
	return nibble(maxi(0, amount))


func ecology_die() -> void:
	vitality = 0.0
	leaf_count = 0
	_visual_dirty = true
	queue_free()


func graze_palatability() -> float:
	return clampf(palatability * vitality, 0.05, 1.0)


func effective_shade_radius() -> float:
	return shade_radius * lerpf(0.7, 1.15, leaf_size / 0.5)


# World-space radius the leaves actually cover, from the _build_* layouts:
# a frogbit ring sits at 0.7 leaf_size with leaves 1.0 leaf_size across, a
# duckweed frond is ~0.6 leaf_size. The water shader opens the underside
# mirror over this disc.
func canopy_radius() -> float:
	var k: float = 1.0
	match morph:
		"frogbit":
			k = 1.2
		"water_lettuce", "water_hyacinth":
			k = 1.05
		"duckweed", "azolla", "riccia":
			k = 0.65
		"lily_pad":
			k = 1.35
	return leaf_size * k * maxf(scale.x, 0.1)


func root_world_positions() -> Array:
	var out: Array = []
	var n: int = 3
	for i in n:
		var ang: float = float(i) / float(n) * TAU
		var rx: float = cos(ang) * leaf_size * 0.2
		var rz: float = sin(ang) * leaf_size * 0.2
		out.append(global_position + Vector3(rx, -root_length_current * 0.5, rz))
	return out


func is_fry_cover() -> bool:
	return root_length_current > 0.4 and uses_curtain_roots()


func surface_sink() -> float:
	return _decay_sink


func should_remove() -> bool:
	return vitality <= 0.02


# ---- Mesh construction ----

func _shell_cache_key() -> String:
	var flower_k: int = flower_stage if flower_stage != FlowerStage.NONE else 0
	var root_q: int = int(snappedf(root_length_current, 0.25) * 4.0)
	var flags: int = (1 if quilted else 0) | (2 if wavy else 0)
	return "%s|%s|%s|%d|%d|%d|rq%d|f%d" % [
		morph, root_habit, division_mode, leaf_count, bud_stage, flower_k, root_q, flags,
	]


func _mount_cached_shell(shell: Node3D) -> void:
	for c in shell.get_children():
		add_child(c.duplicate())


func _store_shell_cache(key: String) -> void:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var shutdown: Callable = clear_shell_cache
		if not (ml as SceneTree).root.tree_exiting.is_connected(shutdown):
			(ml as SceneTree).root.tree_exiting.connect(shutdown)
	var shell := Node3D.new()
	for c in get_children():
		shell.add_child(c.duplicate())
	if _morph_shell_cache.has(key):
		(_morph_shell_cache[key] as Node3D).free()
	_morph_shell_order.erase(key)
	_morph_shell_cache[key] = shell
	_morph_shell_order.append(key)
	while _morph_shell_order.size() > MORPH_SHELL_CACHE_LIMIT:
		var oldest: String = _morph_shell_order.pop_front()
		var retired: Node3D = _morph_shell_cache[oldest]
		_morph_shell_cache.erase(oldest)
		retired.free()


static func clear_shell_cache() -> void:
	for shell: Node3D in _morph_shell_cache.values():
		if is_instance_valid(shell):
			shell.free()
	_morph_shell_cache.clear()
	_morph_shell_order.clear()


func _build() -> void:
	if _clump_seed == 0 and id != "":
		_clump_seed = _seed_from_id(id)
	for c in get_children():
		# Deferred deletion alone leaves old parts available to duplicate into
		# the new cache entry, especially on several rebuilds in one frame.
		remove_child(c)
		c.queue_free()
	var key: String = _shell_cache_key()
	if _morph_shell_cache.has(key):
		_morph_shell_order.erase(key)
		_morph_shell_order.append(key)
		_mount_cached_shell(_morph_shell_cache[key] as Node3D)
	else:
		match morph:
			"frogbit": _build_frogbit()
			"salvinia": _build_salvinia()
			"water_lettuce": _build_water_lettuce()
			"red_root": _build_red_root()
			"azolla": _build_azolla()
			"water_hyacinth": _build_water_hyacinth()
			"water_spangle": _build_water_spangle()
			"lily_pad": _build_lily_pad()
			"riccia": _build_riccia()
			_: _build_duckweed()
		if bud_stage == BudStage.SWELL:
			_add_swell_bud_mesh()
		if flower_stage != FlowerStage.NONE:
			_add_flower_voxel()
		_store_shell_cache(key)
	_visual_dirty = true
	_update_root_lod()


func _ring_color(i: int, n: int) -> Color:
	return base_color.lerp(tip_color, float(i) / float(maxi(1, n - 1)))


func _leaf_jitter(sz: Vector3) -> Vector3:
	if not quilted and not wavy:
		return sz
	return Vector3(
		sz.x * randf_range(0.92, 1.08),
		sz.y,
		sz.z * randf_range(0.92, 1.08),
	)


static func _seed_from_id(seed_id: String) -> int:
	var h: int = 0
	for i in seed_id.length():
		h = int((h * 31 + seed_id.unicode_at(i)) & 0x7fffffff)
	return h if h != 0 else 1


static func duckweed_colony_jitter(clump_seed: int, base_xz: Vector2,
		colony_radius: float = 0.35) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = clump_seed if clump_seed != 0 else 1
	var ang: float = rng.randf() * TAU
	var r: float = colony_radius * sqrt(rng.randf()) * 0.55
	return base_xz + Vector2(cos(ang) * r, sin(ang) * r)


func _clump_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = _clump_seed if _clump_seed != 0 else _seed_from_id(morph)
	return rng


func _make_floater_foliage(color: Color, radial_veins: float = 0.0,
		underside_amt: float = 0.0) -> ShaderMaterial:
	var mat: ShaderMaterial = VoxelMat.make_foliage(color).duplicate() as ShaderMaterial
	if radial_veins > 0.0:
		mat.set_shader_parameter("leaf_radial_veins", radial_veins)
	if underside_amt > 0.0:
		mat.set_shader_parameter("underside_amount", underside_amt)
		mat.set_shader_parameter("underside_tint", Vector3(0.48, 0.58, 0.32))
	return mat


func _apply_frogbit_pad_paint(mi: MeshInstance3D, color: Color, vein_strength: float,
		underside: bool) -> void:
	mi.material_override = _make_floater_foliage(
		color, vein_strength, 0.42 if underside else 0.18)


func _leaf(pos: Vector3, size: Vector3, color: Color, rot: Vector3 = Vector3.ZERO,
		underside: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sz: Vector3 = _leaf_jitter(size)
	mi.mesh = VoxelMat.get_box(sz)
	var col: Color = color
	if underside and underside_tone is Color:
		col = (underside_tone as Color).lerp(color, 0.35)
	elif underside:
		col = color.darkened(0.25)
	mi.material_override = VoxelMat.make_foliage(col)
	_configure_mesh_instance(mi)
	add_child(mi)
	mi.position = pos
	if rot != Vector3.ZERO:
		mi.rotation = rot
	mi.name = "leaf_%d" % get_child_count()
	# Wet meniscus rim (#45) — skip on tiny mats; doubles mesh count for duckweed.
	if absf(pos.y) < 0.05 and morph not in ["duckweed", "azolla"]:
		var rim := MeshInstance3D.new()
		rim.mesh = VoxelMat.get_box(Vector3(sz.x * 1.02, 0.03, sz.z * 1.02))
		rim.material_override = VoxelMat.make(Color8(200, 235, 245))
		_configure_mesh_instance(rim)
		rim.position = pos + Vector3(0, -0.02, 0)
		rim.name = "meniscus"
		add_child(rim)
	return mi


func _root_strands(count: int, length: float, spread: float = 1.0) -> void:
	# REAL_TANK_FIDELITY #58–60 — hanging roots as a real vertical element,
	# with biofilm fuzz on older strands. Dispatched by root_habit (PA-B10).
	match root_habit:
		FloaterGenome.ROOT_NONE:
			return
		FloaterGenome.ROOT_FALSE_LEAF:
			_false_root_leaf(length)
			_maybe_trapped_bubbles()
			return
		FloaterGenome.ROOT_SINGLE:
			count = 1
		FloaterGenome.ROOT_CURTAIN:
			pass
		_:
			pass
	var root_color: Color = base_color.darkened(0.45)
	if morph == "water_hyacinth":
		length = maxf(length, 2.8)
		count = maxi(count, 6)
	var bio_col: Color = root_color.lerp(Color8(200, 195, 170), clampf(root_biofilm, 0.0, 1.0) * 0.65)
	if uses_curtain_roots():
		_root_curtain(count * 4, length, spread)
	else:
		for i in count:
			var ang: float = float(i) / float(maxi(1, count)) * TAU
			var rx: float = cos(ang) * leaf_size * 0.18 * spread
			var rz: float = sin(ang) * leaf_size * 0.18 * spread
			var seg_len: float = length * (0.7 + 0.5 * float((i % 3)) / 2.0)
			var mi := MeshInstance3D.new()
			mi.mesh = VoxelMat.get_box(Vector3(0.05 + root_biofilm * 0.03, seg_len, 0.05 + root_biofilm * 0.03))
			var mat: ShaderMaterial = VoxelMat.make_foliage(bio_col)
			mat.set_shader_parameter("sss_strength", 0.42)
			mi.material_override = mat
			_configure_mesh_instance(mi)
			mi.name = "root_%d" % i
			mi.set_meta("root_sway", true)
			mi.set_meta("root_phase", ang)
			add_child(mi)
			mi.position = Vector3(rx, -seg_len * 0.5 - 0.02, rz)
	_maybe_trapped_bubbles()


func _maybe_trapped_bubbles() -> void:
	# REAL_TANK_FIDELITY #64 — bubbles trapped under floating leaves.
	if morph not in ["water_hyacinth", "salvinia", "frogbit", "water_lettuce"]:
		return
	var trapped: int = 2 if morph == "duckweed" else 4
	for bi in trapped:
		var bub := MeshInstance3D.new()
		bub.name = "TrappedBubble"
		var bs: float = randf_range(0.04, 0.07)
		bub.mesh = VoxelMat.get_box(Vector3(bs, bs, bs))
		bub.material_override = VoxelMat.make_bubble()
		bub.position = Vector3(
			randf_range(-leaf_size * 0.35, leaf_size * 0.35),
			-0.06 - randf() * 0.08,
			randf_range(-leaf_size * 0.35, leaf_size * 0.35))
		add_child(bub)


# Salvinia / water spangle — dissected submerged leaf standing in for roots.
func _false_root_leaf(length: float) -> void:
	var len_y: float = maxf(length, leaf_size * 0.55)
	var lobes: int = 5
	var stem_col: Color = base_color.darkened(0.28).lerp(Color8(90, 110, 70), 0.35)
	var stem := MeshInstance3D.new()
	stem.mesh = VoxelMat.get_box(Vector3(leaf_size * 0.06, len_y * 0.55, leaf_size * 0.06))
	stem.material_override = VoxelMat.make_foliage(stem_col)
	_configure_mesh_instance(stem)
	stem.name = "false_root_stem"
	stem.set_meta("root_sway", true)
	add_child(stem)
	stem.position = Vector3(0.0, -len_y * 0.28 - 0.02, 0.0)
	for i in lobes:
		var t: float = float(i) / float(maxi(1, lobes - 1))
		var ang: float = lerpf(-1.1, 1.1, t)
		var lobe := MeshInstance3D.new()
		var lw: float = leaf_size * lerpf(0.22, 0.12, absf(t - 0.5) * 2.0)
		var lh: float = len_y * lerpf(0.42, 0.28, absf(t - 0.5) * 2.0)
		lobe.mesh = VoxelMat.get_box(Vector3(lw, lh, leaf_size * 0.045))
		lobe.material_override = VoxelMat.make_foliage(stem_col.lightened(0.06 * float(i % 2)))
		_configure_mesh_instance(lobe)
		lobe.name = "false_root_%d" % i
		lobe.set_meta("root_sway", true)
		lobe.set_meta("root_phase", ang)
		add_child(lobe)
		lobe.position = Vector3(sin(ang) * leaf_size * 0.18, -len_y * lerpf(0.45, 0.75, t) - 0.02, 0.0)
		lobe.rotation = Vector3(0.15, 0.0, ang * 0.55)


# Daughter visible while SWELL (#566 / I42.d) — attach shape follows division_mode.
func _add_swell_bud_mesh() -> void:
	var s: float = leaf_size * 0.28
	match division_mode:
		FloaterGenome.DIV_POUCH_BUD:
			# Pocket-attached daughter on the parent frond margin.
			_leaf(Vector3(leaf_size * 0.30, 0.04, 0.0),
				Vector3(s * 0.55, 0.05, s * 0.55), tip_color)
		FloaterGenome.DIV_RHIZOME_FRAGMENT:
			_leaf(Vector3(0.0, 0.02, leaf_size * 0.55),
				Vector3(s * 0.7, 0.04, s * 0.45), tip_color)
		FloaterGenome.DIV_THALLUS_FORK:
			_leaf(Vector3(leaf_size * 0.22, 0.02, leaf_size * 0.18),
				Vector3(s * 0.5, 0.035, s * 0.28), tip_color,
				Vector3(0.0, -0.4, 0.0))
			_leaf(Vector3(-leaf_size * 0.22, 0.02, leaf_size * 0.18),
				Vector3(s * 0.5, 0.035, s * 0.28), tip_color,
				Vector3(0.0, 0.4, 0.0))
		FloaterGenome.DIV_RIM_OFFSET:
			_leaf(Vector3(leaf_size * 0.78, 0.03, 0.0),
				Vector3(s * 0.65, 0.05, s * 0.65), tip_color)
		_:
			_leaf(Vector3(leaf_size * 0.3, 0.04, 0.0),
				Vector3(s * 0.5, 0.05, s * 0.5), tip_color)


static func _root_curtain_material() -> ShaderMaterial:
	if _root_curtain_mat == null:
		_root_curtain_mat = ShaderMaterial.new()
		_root_curtain_mat.shader = load("res://shaders/floater_roots.gdshader") as Shader
	return _root_curtain_mat


# One merged mesh for the whole root mass: `count` strands of varied length
# hung in a disc under the crown, each two crossed ribbons so it has width
# from any yaw. Pale at the crown, red-brown through the body, dark at the
# tip; biofilm dulls it toward beige. See floater_roots.gdshader for the
# UV/UV2/COLOR contract and why the hairs are a fragment pattern.
func _root_curtain(count: int, length: float, spread: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bio: float = clampf(root_biofilm, 0.0, 1.0) * 0.55
	var film := Color8(196, 186, 160)
	var crown: Color = Color8(232, 226, 210).lerp(film, bio)
	var body: Color = Color8(214, 204, 184).lerp(film, bio)
	var tip: Color = Color8(96, 78, 58).lerp(film, bio * 0.6)
	if morph == "red_root":
		var red_k: float = clampf(maxf(redroot_response, 0.55), 0.0, 1.0)
		crown = crown.lerp(Color8(235, 86, 88), red_k)
		body = body.lerp(Color8(196, 38, 46), red_k)
		tip = tip.lerp(Color8(116, 22, 30), red_k)
	# Thin: overlapping wide ribbons merge into one solid post (first capture).
	var half_w: float = clampf(0.016 + length * 0.006, 0.016, 0.032)
	var base_i: int = 0
	for i in count:
		var ang: float = randf() * TAU
		# Hung across the whole crown, not a 0.07 tuft at its centre - the
		# tuft read as a single brown post from below.
		var rad: float = leaf_size * spread * lerpf(0.12, 0.8, sqrt(randf()))
		var out_dir := Vector2(cos(ang), sin(ang))
		var root_xz: Vector2 = out_dir * rad
		# A few long leaders, most strands shorter: a curtain, not a comb.
		var seg_len: float = length * lerpf(0.5, 1.0, pow(randf(), 0.6))
		var segs: int = clampi(int(seg_len / 0.16), 3, 12)
		var phase: float = randf() * TAU
		# Strands fan outward as they hang, plus a little wander.
		var bend: Vector2 = out_dir * seg_len * randf_range(0.05, 0.14) \
			+ Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * 0.03 * seg_len
		for ribbon in 2:
			var a: float = phase + float(ribbon) * PI * 0.5
			var side := Vector3(cos(a), 0.0, sin(a))
			for k in segs + 1:
				var v: float = float(k) / float(segs)
				var c := Vector3(root_xz.x + bend.x * v * v, -0.02 - v * seg_len,
					root_xz.y + bend.y * v * v)
				var hw: float = half_w * lerpf(1.0, 0.6, v)
				var col: Color = crown.lerp(body, smoothstep(0.0, 0.3, v)) if v < 0.5 \
					else body.lerp(tip, smoothstep(0.5, 1.0, v))
				col = col.srgb_to_linear()
				for sgn in [-1.0, 1.0]:
					st.set_color(col)
					st.set_uv(Vector2(sgn, v))
					st.set_uv2(Vector2(phase, seg_len))
					st.add_vertex(c + side * hw * float(sgn))
			for k in segs:
				var a0: int = base_i + k * 2
				st.add_index(a0)
				st.add_index(a0 + 1)
				st.add_index(a0 + 2)
				st.add_index(a0 + 1)
				st.add_index(a0 + 3)
				st.add_index(a0 + 2)
			base_i += (segs + 1) * 2
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _root_curtain_material()
	_configure_mesh_instance(mi)
	# Roots hang in the water, not on top of it: draw in the normal opaque
	# order like every other submerged thing, not above the volume.
	mi.sorting_offset = 0.0
	mi.name = "root_curtain"
	mi.set_meta("root_curtain", true)
	add_child(mi)


func _build_duckweed() -> void:
	var rng: RandomNumberGenerator = _clump_rng()
	var n: int = clampi(maxi(leaf_count, 4), 4, 9)
	var s: float = leaf_size * 0.32
	var colony_n: int = 1 if n <= 5 else rng.randi_range(1, 2)
	var centers: Array[Vector2] = []
	for _ci in colony_n:
		var hub_ang: float = rng.randf() * TAU
		var hub_r: float = leaf_size * lerpf(0.08, 0.38, sqrt(rng.randf()))
		centers.append(Vector2(cos(hub_ang) * hub_r, sin(hub_ang) * hub_r))
	var per_colony: int = int(ceil(float(n) / float(colony_n)))
	var placed: int = 0
	for ci in colony_n:
		var hub: Vector2 = centers[ci]
		var here: int = mini(per_colony, n - placed)
		for _fi in here:
			var jitter: Vector2 = Vector2(
				rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			if jitter.length_squared() > 1e-4:
				jitter = jitter.normalized() * s * rng.randf_range(0.22, 0.92)
			else:
				jitter = Vector2.ZERO
			var off: Vector2 = hub + jitter
			var sx: float = s * rng.randf_range(0.86, 1.06)
			_leaf(
				Vector3(off.x, rng.randf_range(-0.012, 0.018), off.y),
				Vector3(sx, 0.04, sx * rng.randf_range(0.92, 1.04)),
				Color8(120, 210, 70))
			placed += 1
	_root_strands(1, root_length_current * 0.5, 0.4)


# VISUAL_TRUTH #282 — round surface pad with radial notch + red underside.
func _build_lily_pad() -> void:
	var pad: float = leaf_size * 0.58
	var hub_col: Color = Color8(108, 162, 78)
	_lily_pad_radial_disc(Vector3.ZERO, pad, hub_col)
	var n: int = clampi(maxi(leaf_count - 1, 0), 0, 2)
	for i in n:
		var ang: float = float(i + 1) / float(n + 1) * TAU + 0.35
		var r: float = leaf_size * 0.68
		var col: Color = _ring_color(i, maxi(n, 1))
		var off := Vector3(cos(ang) * r, 0.015, sin(ang) * r)
		_lily_pad_radial_disc(off, pad * 0.88, col)
	_root_strands(1, root_length_current * 0.32, 0.35)


func _lily_pad_radial_disc(center: Vector3, radius: float, col: Color) -> void:
	var cell: float = leaf_size * 0.20
	var notch_ang: float = 0.0
	var cols: int = int(ceil(radius / cell)) + 1
	for dx in range(-cols, cols + 1):
		for dz in range(-cols, cols + 1):
			var lx: float = float(dx) * cell
			var lz: float = float(dz) * cell
			if Vector2(lx, lz).length() > radius:
				continue
			var ang: float = atan2(lx, lz)
			if absf(wrapf(ang - notch_ang, -PI, PI)) < 0.42 and lz > cell * 0.15:
				continue
			var vox := _leaf(center + Vector3(lx, 0.0, lz),
				Vector3(cell * 0.88, 0.055, cell * 0.88), col,
				Vector3.ZERO, true)
			_apply_frogbit_pad_paint(vox, col, 0.86, true)


func _build_frogbit() -> void:
	var n: int = clampi(leaf_count, 5, 8)
	var pad: float = leaf_size * 0.52
	var hub_col: Color = Color8(214, 230, 186)
	var hub := _leaf(Vector3.ZERO, Vector3(pad, 0.08, pad), hub_col)
	_apply_frogbit_pad_paint(hub, hub_col, 0.94, false)
	for i in n:
		var ang: float = float(i) / float(n) * TAU + 0.08 * sin(float(i) * 1.7)
		var r: float = leaf_size * lerpf(0.58, 0.76, float(i % 3) / 2.0)
		var ring_col: Color = _ring_color(i, n)
		var ring := _leaf(Vector3(cos(ang) * r, 0.02, sin(ang) * r),
			Vector3(pad * 1.05, 0.08, pad * 1.05), ring_col,
			Vector3(0, ang, 0), true)
		_apply_frogbit_pad_paint(ring, ring_col, 0.88, true)
	_build_frogbit_root_beard()


func _build_frogbit_root_beard() -> void:
	var beard_len: float = root_length_current * 1.35
	var spread: float = 1.15
	var strands: int = clampi(maxi(6, int(round(float(leaf_count) * 1.1))), 6, 12)
	_root_strands(strands, beard_len, spread)


func _build_salvinia() -> void:
	# VISUAL_TRUTH #285 — paired floating ovals with a bright trichome row.
	var pairs: int = clampi(int(round(float(leaf_count) / 2.0)), 2, 4)
	for i in pairs:
		var z: float = (float(i) - float(pairs) * 0.5) * leaf_size * 0.95
		var col: Color = _ring_color(i, pairs)
		for side in [-1.0, 1.0]:
			var center := Vector3(side * leaf_size * 0.52, 0.02, z)
			_leaf(center,
				Vector3(leaf_size * 0.62, 0.055, leaf_size * 0.46), col,
				Vector3(0.0, side * 0.08, 0.0))
			_leaf(center + Vector3(0.0, 0.0, side * leaf_size * 0.14),
				Vector3(leaf_size * 0.42, 0.045, leaf_size * 0.34), col.lightened(0.05),
				Vector3(0.0, side * 0.12, 0.0))
			_salvinia_hair_row(center)
	_root_strands(2, root_length_current * 0.6, 0.5)


func _salvinia_hair_row(center: Vector3) -> void:
	var hairs: int = 5
	var pick: Color = Color8(238, 248, 214)
	for h in hairs:
		var t: float = float(h) / float(maxi(1, hairs - 1))
		var hz: float = (t - 0.5) * leaf_size * 0.52
		var bump := MeshInstance3D.new()
		bump.mesh = VoxelMat.get_box(Vector3(leaf_size * 0.065, 0.038, leaf_size * 0.065))
		bump.material_override = VoxelMat.make_foliage(pick)
		_configure_mesh_instance(bump)
		bump.position = center + Vector3(0.0, 0.075, hz)
		bump.name = "hair_%d" % h
		add_child(bump)


func _build_water_lettuce() -> void:
	# VISUAL_TRUTH #286 — rosette funnel with ribbed, upturned leaves.
	var n: int = clampi(leaf_count, 5, 8)
	var cup_y: float = leaf_size * 0.42
	_leaf(Vector3.ZERO, Vector3(leaf_size * 0.22, 0.08, leaf_size * 0.22),
		Color8(150, 188, 108).lightened(0.06))
	for i in n:
		var ang: float = float(i) / float(n) * TAU
		var tier: float = float(i % 3) / 2.0
		var r: float = leaf_size * lerpf(0.62, 0.34, tier)
		var wall_tilt: float = lerpf(0.42, 0.78, tier)
		var y: float = cup_y * lerpf(0.55, 1.05, tier)
		var pos := Vector3(cos(ang) * r, y, sin(ang) * r)
		var leaf_col: Color = Color8(186, 214, 150)
		var leaf := _leaf(pos,
			Vector3(leaf_size * 0.46, 0.085, leaf_size * 0.88), leaf_col,
			Vector3(0.0, -ang, wall_tilt), true)
		leaf.rotation.x += 0.12
		for rib_i in 3:
			var rib_t: float = float(rib_i) / 2.0
			var rib_offset: float = (rib_t - 0.5) * leaf_size * 0.34
			var rib := _leaf(pos + Vector3(sin(ang) * rib_offset, leaf_size * 0.05, -cos(ang) * rib_offset),
				Vector3(leaf_size * 0.06, 0.028, leaf_size * 0.78), Color8(118, 148, 88))
			rib.rotation = leaf.rotation
	_root_strands(8, root_length_current * 1.2, 1.5)


func _build_red_root() -> void:
	var n: int = clampi(leaf_count, 3, 6)
	var blush: float = clampf(redroot_response, 0.0, 1.0)
	var top_col: Color = Color8(74, 146, 60).lerp(Color8(178, 56, 62), blush * 0.65)
	for i in n:
		var ang: float = float(i) / float(n) * TAU + randf_range(-0.18, 0.18)
		var r: float = leaf_size * lerpf(0.46, 0.64, float(i % 2))
		var tilt: Vector3 = Vector3(0.08, ang, 0.06)
		_leaf(Vector3(cos(ang) * r, 0.0, sin(ang) * r),
			Vector3(leaf_size * 0.92, 0.04, leaf_size * 0.78), Color8(168, 40, 48), tilt)
		_leaf(Vector3(cos(ang) * r, 0.022, sin(ang) * r),
			Vector3(leaf_size * 0.68, 0.048, leaf_size * 0.58), top_col, tilt)
	var strands: int = clampi(5 + (3 if redroot_response > 0.5 else 0), 5, 9)
	_root_strands(strands, root_length_current * 1.15, 0.95)


func _build_azolla() -> void:
	var n: int = clampi(leaf_count, 3, 6)
	var s: float = leaf_size * 0.55
	var blush: float = clampf(redroot_response, 0.0, 1.0)
	var base_col: Color = Color8(78, 150, 62).lerp(Color8(176, 74, 52), blush * 0.65)
	for i in n:
		var ang: float = float(i) / float(n) * TAU
		var frond_col: Color = base_col.lightened(0.06 * sin(float(i) * 1.9))
		_leaf(Vector3(cos(ang) * s * 0.34, 0.008 * float(i % 2), sin(ang) * s * 0.34),
			Vector3(s * 0.42, 0.034, s * 0.72), frond_col,
			Vector3(0.14, -ang, 0.28))
	_root_strands(1, root_length_current * 0.35, 0.3)


# VISUAL_TRUTH #288 — bright lime mat tuft; heavy_pearler in MORPH_META.
func _build_riccia() -> void:
	var rng: RandomNumberGenerator = _clump_rng()
	var n: int = clampi(maxi(leaf_count, 5), 5, 12)
	var hub: Color = Color8(118, 214, 62)
	var tip: Color = Color8(168, 248, 98)
	var cell: float = leaf_size * 0.14
	const GOLDEN_ANGLE: float = 2.39996323
	for i in n:
		var theta: float = float(i) * GOLDEN_ANGLE + rng.randf_range(-0.08, 0.08)
		var r: float = minf(cell * sqrt(float(i) + 1.0) * rng.randf_range(0.82, 1.05),
			leaf_size * 0.44)
		var y: float = rng.randf_range(-0.012, 0.028)
		var col: Color = hub.lerp(tip, float(i) / float(maxi(1, n - 1)))
		var sz: float = cell * rng.randf_range(0.9, 1.1)
		_leaf(
			Vector3(cos(theta) * r, y, sin(theta) * r),
			Vector3(sz * 1.32, 0.032, sz * 0.68), col,
			Vector3(0.08, -theta, 0.06))
		if i % 3 == 0:
			_leaf(
				Vector3(cos(theta) * r * 0.55, y + 0.018, sin(theta) * r * 0.55),
				Vector3(sz * 0.85, 0.026, sz * 0.48), col.lightened(0.1),
				Vector3(0.10, -theta + 0.52, -0.06))
	_root_strands(1, root_length_current * 0.22, 0.22)


func _build_water_hyacinth() -> void:
	var n: int = clampi(leaf_count, 4, 7)
	for i in n:
		var ang: float = float(i) / float(n) * TAU
		var r: float = leaf_size * 0.56
		var leaf := _leaf(Vector3(cos(ang) * r, leaf_size * 0.22, sin(ang) * r),
			Vector3(leaf_size * 0.58, 0.06, leaf_size * 0.64), _ring_color(i, n))
		leaf.rotation = Vector3(0.18, -ang, 0.42)
		# Inflated buoyant petiole bladder at the base of each spoon leaf.
		_leaf(Vector3(cos(ang) * r * 0.48, leaf_size * 0.08, sin(ang) * r * 0.48),
			Vector3(leaf_size * 0.22, leaf_size * 0.18, leaf_size * 0.22), Color8(86, 146, 68),
			Vector3(0.0, -ang, 0.0))
	_root_strands(6, root_length_current * 1.1, 1.2)
	# Central crown rosette base.
	_leaf(Vector3.ZERO, Vector3(leaf_size * 0.38, leaf_size * 0.26, leaf_size * 0.38), Color8(70, 130, 60))


func _build_water_spangle() -> void:
	var pairs: int = clampi(int(round(float(leaf_count) / 2.0)), 2, 5)
	for i in pairs:
		var z: float = (float(i) - float(pairs) * 0.5) * leaf_size * 0.8
		for side in [-1.0, 1.0]:
			_leaf(Vector3(side * leaf_size * 0.45, 0.01, z),
				Vector3(leaf_size * 0.85, 0.05, leaf_size * 0.55), Color8(96, 160, 78))
			var crease := _leaf(Vector3(side * leaf_size * 0.45, 0.03, z),
				Vector3(leaf_size * 0.08, 0.02, leaf_size * 0.5), Color8(48, 90, 40))
			crease.rotation.y = 0.0
	_root_strands(2, root_length_current * 0.45, 0.45)


# Bloom on a floater. Sized and seated RELATIVE TO THE LEAF (#19 follow-up).
#
# This used to be a single 0.12 cube at `leaf_size * 0.25` above the origin.
# A floater's main leaf is only `leaf_size * 0.55` (≈0.165) across and 0.07
# thick, so that cube was ~73% of the whole leaf's width, TALLER than the
# leaf is wide, and hovering clear above it — it read as a pastel block
# bobbing near the plant rather than a flower on it.
#
# Now: a flat petal plate seated into the leaf surface plus a small center
# pip, both scaled from leaf_size so a big floater gets a big bloom and a
# duckweed frond gets a speck.
func _add_flower_voxel() -> void:
	var open: bool = flower_stage == FlowerStage.OPEN
	# Fractions of leaf_size, not absolute units — the old bug was a fixed
	# size that swamped small morphs.
	var petal_w: float = leaf_size * (0.30 if open else 0.17)
	var petal_h: float = leaf_size * 0.055
	var bloom: Color = Color8(240, 200, 220) if open else Color8(180, 140, 90)
	if morph == "water_hyacinth":
		bloom = Color8(168, 120, 210)
		petal_w *= 0.45
		petal_h = leaf_size * 0.22
	elif morph == "frogbit":
		bloom = Color8(246, 246, 240)
		petal_w *= 0.62
	# Leaf plate is 0.07 tall and centred on y=0, so its top is ~0.035.
	# Seat the bloom just into that surface instead of floating above it.
	var seat_y: float = 0.030

	var petals := MeshInstance3D.new()
	petals.mesh = VoxelMat.get_box(Vector3(petal_w, petal_h, petal_w * 0.85))
	petals.material_override = VoxelMat.make_foliage(bloom)
	_configure_mesh_instance(petals)
	petals.position = Vector3(0, seat_y, 0)
	petals.name = "flower"
	add_child(petals)
	if morph == "water_hyacinth" and open:
		for i in 3:
			var floret := MeshInstance3D.new()
			floret.mesh = VoxelMat.get_box(Vector3(petal_w * 0.7, petal_h * 0.45, petal_w * 0.7))
			floret.material_override = VoxelMat.make_foliage(bloom.lightened(0.08 * float(i)))
			floret.position = Vector3(0, seat_y + petal_h * float(i + 1) * 0.7, 0)
			add_child(floret)

	# Center pip only once open — a closed bud is a single form.
	if not open:
		return
	var pip := MeshInstance3D.new()
	var pip_w: float = petal_w * 0.36
	pip.mesh = VoxelMat.get_box(Vector3(pip_w, petal_h * 1.4, pip_w))
	pip.material_override = VoxelMat.make_foliage(Color8(250, 235, 180))
	_configure_mesh_instance(pip)
	pip.position = Vector3(0, seat_y + petal_h * 0.7, 0)
	pip.name = "flower_center"
	add_child(pip)


# ---- Save / load v2 ----

func to_state() -> Dictionary:
	return {
		"floater_version": STATE_VERSION,
		"id": id,
		"pos": SaveHelpers.vec3_to_array(position),
		"rot_y": rotation.y,
		"morph": morph,
		"leaf_size": leaf_size,
		"leaf_count": leaf_count,
		"root_length": root_length,
		"root_habit": root_habit,
		"division_mode": division_mode,
		"base_color": SaveHelpers.color_to_array(base_color),
		"tip_color": SaveHelpers.color_to_array(tip_color),
		"spread_rate": spread_rate,
		"redroot_response": redroot_response,
		"palatability": palatability,
		"root_biofilm_rate": root_biofilm_rate,
		"shade_radius": shade_radius,
		"co2_independence": co2_independence,
		"nitrogen_fixer": nitrogen_fixer,
		"temp_min": temp_min,
		"temp_max": temp_max,
		"generation": generation,
		"parent_lineage": parent_lineage,
		"species_id": species_id,
		"plant_name": plant_name,
		"vitality": vitality,
		"age_s": age_s,
		"root_biofilm": root_biofilm,
		"light_exposure_avg": _light_exposure_avg,
		"root_length_current": root_length_current,
		"bud_stage": bud_stage,
		"flower_stage": flower_stage,
		"turion_buried": turion_buried,
		"linked_parent_id": linked_parent_id,
		"chain_siblings": chain_siblings,
	}


static func _to_color(v: Variant) -> Color:
	if v is Color:
		return v
	if v is Array and (v as Array).size() >= 3:
		var a: Array = v
		return Color(float(a[0]), float(a[1]), float(a[2]),
			float(a[3]) if a.size() >= 4 else 1.0)
	return Color8(70, 130, 60)
