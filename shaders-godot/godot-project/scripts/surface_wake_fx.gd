# Surface wake + feed splash helpers (VISUAL_TRUTH #039, #040).
# Pure spawn/geometry API — wiring from World / SimDriver is separate.
class_name SurfaceWakeFx
extends RefCounted

const BEAD_LIFETIME: float = 0.3

const _FOAM_MAX_BUBBLES: int = 20
const _FOAM_LIFETIME_MIN: float = 18.0
const _FOAM_LIFETIME_MAX: float = 42.0
const _FOAM_STRIP_HALF_LEN: float = 0.22
const _FOAM_STRIP_HALF_WIDTH: float = 0.045

## Surface raft bubbles (#038–#336); state from [method SurfaceBubbleRaft.create_state].
class SurfaceBubbleRaft:
	const MAX_COUNT: int = 24
	const MERGE_TOUCH: float = 0.88
	const BULGE_PEAK: float = 0.22
	const BULGE_DECAY: float = 4.6

	static func create_state(parent: Node3D, surface_y: float) -> Dictionary:
		return {
			"parent": parent,
			"surface_y": surface_y,
			"bubbles": [],
		}


## Two ring origins behind [param pos] for a dorsal V-ripple (#030's ring_origin).
static func dorsal_v_ripple_origins(pos: Vector3, heading: Vector2) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var h: Vector2 = heading
	if h.length_squared() < 1e-8:
		h = Vector2(0.0, -1.0)
	else:
		h = h.normalized()
	var side := Vector2(-h.y, h.x)
	const BACK: float = 0.32
	const SPREAD: float = 0.17
	var y: float = pos.y
	out.append(Vector3(
		pos.x + side.x * SPREAD - h.x * BACK, y,
		pos.z + side.y * SPREAD - h.y * BACK))
	out.append(Vector3(
		pos.x - side.x * SPREAD - h.x * BACK, y,
		pos.z - side.y * SPREAD - h.y * BACK))
	return out


## 2–4 tiny above-surface droplets for 0.3 s when food hits water (#040).
static func spawn_feed_splash_beads(parent: Node3D, pos: Vector3) -> void:
	if AccessibilityRuntime.reduced_motion_enabled():
		return
	if parent == null or not is_instance_valid(parent):
		return
	var surface_y: float = pos.y
	if parent is World:
		surface_y = (parent as World).WATER_HEIGHT
	var n: int = randi_range(2, 4)
	for i in n:
		_spawn_feed_bead(parent, pos, surface_y, i)


## VISUAL_TRUTH #032 — persistent foam strip at the filter return.
static func build_outflow_foam_strip(parent: Node3D, origin: Vector3, dir: Vector2) -> Node3D:
	var root := Node3D.new()
	root.name = "OutflowFoamStrip"
	var flow_dir: Vector2 = dir
	if flow_dir.length_squared() < 1e-8:
		flow_dir = Vector2(0.0, -1.0)
	else:
		flow_dir = flow_dir.normalized()
	var lateral := Vector2(-flow_dir.y, flow_dir.x)
	root.position = origin
	root.set_meta("iaq_foam_flow", flow_dir)
	root.set_meta("iaq_foam_lateral", lateral)
	root.set_meta("iaq_foam_bubbles", [])
	root.set_meta("iaq_foam_spawn_acc", 0.0)
	if parent != null and is_instance_valid(parent):
		parent.add_child(root)
	return root


## Tick persistent outflow foam (#032); strength follows [param agitation].
static func tick_outflow_foam(foam_root: Node3D, dt: float, agitation: float) -> void:
	if foam_root == null or not is_instance_valid(foam_root) or dt <= 0.0:
		return
	if AccessibilityRuntime.reduced_motion_enabled():
		return
	var agg: float = clampf(agitation, 0.0, 1.0)
	if agg < 0.02:
		return
	var flow_v: Variant = foam_root.get_meta("iaq_foam_flow", Vector2(0.0, -1.0))
	var lat_v: Variant = foam_root.get_meta("iaq_foam_lateral", Vector2(1.0, 0.0))
	var flow: Vector2 = flow_v if flow_v is Vector2 else Vector2(0.0, -1.0)
	var lateral: Vector2 = lat_v if lat_v is Vector2 else Vector2(1.0, 0.0)
	var bubbles_v: Variant = foam_root.get_meta("iaq_foam_bubbles", [])
	var bubbles: Array = bubbles_v if bubbles_v is Array else []
	var spawn_acc: float = float(foam_root.get_meta("iaq_foam_spawn_acc", 0.0))
	spawn_acc += dt * lerpf(0.35, 2.8, agg)
	var spawn_n: int = 0
	while spawn_acc >= 1.0 and bubbles.size() + spawn_n < _FOAM_MAX_BUBBLES:
		spawn_acc -= 1.0
		spawn_n += 1
	foam_root.set_meta("iaq_foam_spawn_acc", spawn_acc)
	for _n in spawn_n:
		_spawn_outflow_foam_bubble(foam_root, flow, lateral, agg)
	var alive: Array = []
	for entry_v in bubbles:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var node_v: Variant = entry.get("node")
		if node_v == null or not is_instance_valid(node_v) or not (node_v is MeshInstance3D):
			continue
		var bead: MeshInstance3D = node_v as MeshInstance3D
		var age: float = float(entry.get("age", 0.0)) + dt
		var lifetime: float = maxf(float(entry.get("lifetime", _FOAM_LIFETIME_MIN)), 0.1)
		entry["age"] = age
		var vel: Vector3 = entry.get("vel", Vector3.ZERO)
		bead.position += vel * dt
		var fade_start: float = lifetime - 2.4
		if age >= lifetime:
			bead.queue_free()
			continue
		if age > fade_start:
			var mat_v: Variant = bead.material_override
			if mat_v is ShaderMaterial:
				var fade_k: float = clampf((age - fade_start) / 2.4, 0.0, 1.0)
				var base_a: float = float(entry.get("base_alpha", 0.42))
				var col := Color(0.9, 0.95, 0.98, lerpf(base_a, 0.0, fade_k))
				(mat_v as ShaderMaterial).set_shader_parameter(&"bubble_color", col)
		alive.append(entry)
	foam_root.set_meta("iaq_foam_bubbles", alive)


## Add a risen bubble to the surface raft (#038); capped at 24.
static func spawn_surface_bubble(state: Dictionary, pos: Vector3, radius: float) -> bool:
	if state.is_empty():
		return false
	if AccessibilityRuntime.reduced_motion_enabled():
		return false
	var parent_v: Variant = state.get("parent")
	if parent_v == null or not is_instance_valid(parent_v) or not (parent_v is Node3D):
		return false
	var bubbles_v: Variant = state.get("bubbles", [])
	var bubbles: Array = bubbles_v if bubbles_v is Array else []
	if bubbles.size() >= SurfaceBubbleRaft.MAX_COUNT:
		return false
	var surface_y: float = float(state.get("surface_y", pos.y))
	var r: float = clampf(radius, 0.008, 0.038)
	var bead := MeshInstance3D.new()
	bead.name = "RaftBubble"
	var mesh := SphereMesh.new()
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 5
	mesh.rings = 3
	bead.mesh = mesh
	var base_col := Color(0.84, 0.93, 0.97, 0.48)
	bead.material_override = VoxelMat.make_bubble(base_col, 1.03)
	bead.position = Vector3(pos.x, surface_y + r * 0.35, pos.z)
	(parent_v as Node3D).add_child(bead)
	bubbles.append({
		"node": bead,
		"radius": r,
		"life": randf_range(1.0, 3.0),
		"bulge_t": 0.0,
		"base_alpha": base_col.a,
	})
	state["bubbles"] = bubbles
	return true


## Advance surface raft bubbles (#038); merge (#335); pop events for rings (#336).
static func tick_surface_raft(state: Dictionary, dt: float, flow_vel: Vector2) -> Array[Dictionary]:
	var pops: Array[Dictionary] = []
	if state.is_empty() or dt <= 0.0:
		return pops
	if AccessibilityRuntime.reduced_motion_enabled():
		return pops
	var bubbles_v: Variant = state.get("bubbles", [])
	var bubbles: Array = bubbles_v if bubbles_v is Array else []
	var surface_y: float = float(state.get("surface_y", 0.0))
	var flow: Vector2 = flow_vel
	# Merge pass (#335) — combine touching bubbles before motion/lifetime.
	var merged: Array = _merge_surface_raft_bubbles(bubbles)
	bubbles = merged
	var alive: Array = []
	for entry_v in bubbles:
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v
		var node_v: Variant = entry.get("node")
		if node_v == null or not is_instance_valid(node_v) or not (node_v is MeshInstance3D):
			continue
		var bead: MeshInstance3D = node_v as MeshInstance3D
		var life: float = float(entry.get("life", 0.0)) - dt
		entry["life"] = life
		var bulge_t: float = maxf(0.0, float(entry.get("bulge_t", 0.0)) - dt * SurfaceBubbleRaft.BULGE_DECAY)
		entry["bulge_t"] = bulge_t
		var r: float = float(entry.get("radius", 0.014))
		var p: Vector3 = bead.position
		p.x += flow.x * dt * lerpf(0.55, 1.15, clampf(r * 28.0, 0.0, 1.0))
		p.z += flow.y * dt * lerpf(0.55, 1.15, clampf(r * 28.0, 0.0, 1.0))
		p.y = surface_y + r * 0.35
		bead.position = p
		var bulge_scale: float = 1.0 + bulge_t * SurfaceBubbleRaft.BULGE_PEAK * 3.2
		bead.scale = Vector3(bulge_scale, 1.0 + bulge_t * 0.12, bulge_scale)
		if life <= 0.0:
			pops.append(_raft_pop_event(p))
			bead.queue_free()
			continue
		alive.append(entry)
	state["bubbles"] = alive
	return pops


## Condensation drips under a lidded vessel (#041) — surface ring spawn points.
static func make_lid_drip_state() -> Dictionary:
	return {
		"acc": 0.0,
		"next_in": randf_range(9.0, 24.0),
	}


static func tick_lid_drip_rings(state: Dictionary, dt: float, has_lid: bool,
		half_w: float, half_d: float, surface_y: float) -> Array[Vector3]:
	var rings: Array[Vector3] = []
	if not has_lid or state.is_empty() or dt <= 0.0:
		return rings
	if AccessibilityRuntime.reduced_motion_enabled():
		return rings
	var acc: float = float(state.get("acc", 0.0)) + dt
	var next_in: float = maxf(float(state.get("next_in", 14.0)), 0.5)
	state["acc"] = acc
	if acc < next_in:
		return rings
	state["acc"] = 0.0
	state["next_in"] = randf_range(8.5, 26.0)
	var span_w: float = maxf(half_w, 0.35) * 0.62
	var span_d: float = maxf(half_d, 0.35) * 0.62
	var hit := Vector3(
		randf_range(-span_w, span_w),
		surface_y,
		randf_range(-span_d, span_d))
	rings.append(hit)
	return rings


## VISUAL_TRUTH #042 — surface drop from evaporation (~1 mm/day tank time, capped).
const _EVAP_MM_PER_DAY: float = 1.0
const _EVAP_MM_CAP: float = 45.0
const _EVAP_Y_PER_MM: float = 0.01


static func evaporation_drop_y(days_since_change: float) -> float:
	var days: float = maxf(days_since_change, 0.0)
	var mm: float = minf(days * _EVAP_MM_PER_DAY, _EVAP_MM_CAP)
	return mm * _EVAP_Y_PER_MM


## VISUAL_TRUTH #048 — water-change choreography (pure timing; wiring is separate).
class WaterChangeVisual:
	const MAX_SURFACE_DROP_Y: float = 0.22
	const DRAIN_END: float = 0.38
	const HOLD_END: float = 0.48
	const SHEEN_LINGER: float = 0.72

	## Normalized care-action time 0..1 → surface/glass/stem reads (offsets vs nominal surface).
	static func water_change_phase(t_norm: float) -> Dictionary:
		var t: float = clampf(t_norm, 0.0, 1.0)
		var drain_k: float = 0.0
		if t < DRAIN_END:
			drain_k = smoothstep(0.0, 1.0, t / DRAIN_END)
		elif t < HOLD_END:
			drain_k = 1.0
		else:
			var refill_span: float = maxf(1.0 - HOLD_END, 0.001)
			drain_k = 1.0 - smoothstep(0.0, 1.0, (t - HOLD_END) / refill_span)
		var descent_y: float = drain_k * MAX_SURFACE_DROP_Y
		var refill_k: float = 0.0
		if t >= HOLD_END:
			var refill_span: float = maxf(1.0 - HOLD_END, 0.001)
			refill_k = smoothstep(0.0, 1.0, (t - HOLD_END) / refill_span)
		var refill_offset_y: float = descent_y if t >= HOLD_END else 0.0
		var waterline_y_offset: float = -descent_y
		var sheen_strength: float = 0.0
		if descent_y > 0.001:
			sheen_strength = clampf(drain_k, 0.0, 1.0)
			if t >= HOLD_END:
				sheen_strength *= lerpf(1.0, SHEEN_LINGER, refill_k)
		var slump: float = 0.0
		if drain_k > 0.04:
			slump = drain_k * (0.40 + 0.60 * smoothstep(0.15, 0.90, drain_k))
			if t >= HOLD_END:
				slump *= 1.0 - refill_k
		slump = clampf(slump, 0.0, 1.0)
		return {
			"waterline_y_offset": waterline_y_offset,
			"waterline_descent_y": descent_y,
			"refill_offset_y": refill_offset_y,
			"glass_sheen_top_y": 0.0,
			"glass_sheen_bottom_y": waterline_y_offset,
			"glass_sheen_strength": clampf(sheen_strength, 0.0, 1.0),
			"stem_slump": slump,
		}


## VISUAL_TRUTH #051 — dim inverted ghost quad mirrored above the surface (follow + near surface).
static func update_ceiling_ghost(ghost_node: Node3D, fish_pos: Vector3, surface_y: float,
		is_followed: bool) -> void:
	if ghost_node == null or not is_instance_valid(ghost_node):
		return
	if not is_followed or AccessibilityRuntime.reduced_motion_enabled():
		ghost_node.visible = false
		return
	var below: float = surface_y - fish_pos.y
	if below < -0.04 or below > 0.62:
		ghost_node.visible = false
		return
	ghost_node.visible = true
	var mirror_y: float = surface_y + below
	ghost_node.global_position = Vector3(fish_pos.x, mirror_y, fish_pos.z)
	var near_k: float = 1.0 - clampf(below / 0.62, 0.0, 1.0)
	var dim: float = lerpf(0.28, 0.92, near_k)
	ghost_node.scale = Vector3(dim, -dim, dim)


static func _spawn_feed_bead(parent: Node3D, pos: Vector3, surface_y: float, seed_i: int) -> void:
	var bead := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.011
	mesh.height = 0.022
	mesh.radial_segments = 4
	mesh.rings = 2
	bead.mesh = mesh
	var base := Color(0.88, 0.94, 0.98, 0.58)
	var mat := VoxelMat.make_bubble(base, 1.04)
	bead.material_override = mat
	var ang: float = TAU * float(seed_i) / 4.0 + randf_range(-0.35, 0.35)
	var rad: float = randf_range(0.018, 0.055)
	bead.position = Vector3(
		pos.x + cos(ang) * rad,
		surface_y + randf_range(0.02, 0.05),
		pos.z + sin(ang) * rad)
	parent.add_child(bead)
	var tw := parent.create_tween()
	tw.set_parallel(true)
	var rise: float = randf_range(0.035, 0.09)
	var end_pos: Vector3 = bead.position + Vector3(
		randf_range(-0.025, 0.025), rise, randf_range(-0.025, 0.025))
	tw.tween_property(bead, "position", end_pos, BEAD_LIFETIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var fade_mat := mat.duplicate() as ShaderMaterial
	bead.material_override = fade_mat
	var faded := base
	faded.a = 0.0
	tw.tween_method(_set_bubble_color.bind(fade_mat), base, faded, BEAD_LIFETIME) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(bead.queue_free)


static func _spawn_outflow_foam_bubble(foam_root: Node3D, flow: Vector2, lateral: Vector2,
		agitation: float) -> void:
	var along: float = randf_range(-_FOAM_STRIP_HALF_LEN, _FOAM_STRIP_HALF_LEN)
	var across: float = randf_range(-_FOAM_STRIP_HALF_WIDTH, _FOAM_STRIP_HALF_WIDTH)
	var local := Vector3(
		flow.x * along + lateral.x * across,
		randf_range(-0.012, 0.018),
		flow.y * along + lateral.y * across)
	var bead := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	var r: float = randf_range(0.009, 0.022) * lerpf(0.85, 1.12, agitation)
	mesh.radius = r
	mesh.height = r * 2.0
	mesh.radial_segments = 4
	mesh.rings = 2
	bead.mesh = mesh
	var base_a: float = randf_range(0.32, 0.5)
	var base_col := Color(0.9, 0.95, 0.99, base_a)
	bead.material_override = VoxelMat.make_bubble(base_col, 1.02)
	bead.position = local
	foam_root.add_child(bead)
	var drift := Vector3(
		flow.x * randf_range(0.012, 0.05) + lateral.x * randf_range(-0.02, 0.02),
		randf_range(-0.004, 0.008),
		flow.y * randf_range(0.012, 0.05) + lateral.y * randf_range(-0.02, 0.02))
	var bubbles_v: Variant = foam_root.get_meta("iaq_foam_bubbles", [])
	var bubbles: Array = bubbles_v if bubbles_v is Array else []
	bubbles.append({
		"node": bead,
		"age": 0.0,
		"lifetime": randf_range(_FOAM_LIFETIME_MIN, _FOAM_LIFETIME_MAX),
		"vel": drift,
		"base_alpha": base_a,
	})
	foam_root.set_meta("iaq_foam_bubbles", bubbles)


static func _merge_surface_raft_bubbles(bubbles: Array) -> Array:
	if bubbles.size() < 2:
		return bubbles
	var out: Array = []
	var used: PackedByteArray = PackedByteArray()
	used.resize(bubbles.size())
	for i in bubbles.size():
		if used[i] != 0:
			continue
		var a_v: Variant = bubbles[i]
		if not (a_v is Dictionary):
			used[i] = 1
			continue
		var a: Dictionary = a_v
		var a_node_v: Variant = a.get("node")
		if a_node_v == null or not is_instance_valid(a_node_v):
			used[i] = 1
			continue
		for j in range(i + 1, bubbles.size()):
			if used[j] != 0:
				continue
			var b_v: Variant = bubbles[j]
			if not (b_v is Dictionary):
				used[j] = 1
				continue
			var b: Dictionary = b_v
			var b_node_v: Variant = b.get("node")
			if b_node_v == null or not is_instance_valid(b_node_v):
				used[j] = 1
				continue
			var a_node: Node3D = a_node_v as Node3D
			var b_node: Node3D = b_node_v as Node3D
			var ra: float = float(a.get("radius", 0.012))
			var rb: float = float(b.get("radius", 0.012))
			var touch: float = (ra + rb) * SurfaceBubbleRaft.MERGE_TOUCH
			if a_node.position.distance_to(b_node.position) > touch:
				continue
			var vol_a: float = ra * ra * ra
			var vol_b: float = rb * rb * rb
			var new_r: float = pow(vol_a + vol_b, 1.0 / 3.0)
			new_r = clampf(new_r, 0.008, 0.048)
			var wa: float = vol_a / maxf(vol_a + vol_b, 1e-6)
			var merge_pos: Vector3 = a_node.position.lerp(b_node.position, 1.0 - wa)
			a["radius"] = new_r
			a["life"] = maxf(float(a.get("life", 1.0)), float(b.get("life", 1.0))) + 0.35
			a["bulge_t"] = 0.14
			if a_node is MeshInstance3D:
				var mesh_a: MeshInstance3D = a_node as MeshInstance3D
				if mesh_a.mesh is SphereMesh:
					var sm: SphereMesh = mesh_a.mesh as SphereMesh
					sm.radius = new_r
					sm.height = new_r * 2.0
				mesh_a.position = merge_pos
			b_node.queue_free()
			used[j] = 1
		out.append(a)
		used[i] = 1
	for k in bubbles.size():
		if used[k] != 0:
			continue
		out.append(bubbles[k])
		used[k] = 1
	return out


static func _raft_pop_event(pos: Vector3) -> Dictionary:
	return {
		"pos": pos,
		"droplet_speck": true,
	}


static func _set_bubble_color(c: Color, mat: ShaderMaterial) -> void:
	if mat != null and is_instance_valid(mat):
		mat.set_shader_parameter(&"bubble_color", c)