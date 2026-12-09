# Surface wake + feed splash helpers (VISUAL_TRUTH #039, #040).
# Pure spawn/geometry API — wiring from World / SimDriver is separate.
class_name SurfaceWakeFx
extends RefCounted

const BEAD_LIFETIME: float = 0.3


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


static func _set_bubble_color(c: Color, mat: ShaderMaterial) -> void:
	if mat != null and is_instance_valid(mat):
		mat.set_shader_parameter(&"bubble_color", c)