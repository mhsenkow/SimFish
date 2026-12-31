# Malaysian trumpet snail.
#
# Burrowing snails (Melanoides tuberculata) that spend most of the day
# buried in the substrate and emerge at night to graze. Their tube-shaped
# shells stick up out of the gravel like tiny spirals when they're
# surface-active; during the day they're mostly hidden, with just a
# shell tip visible.
#
# Burrowing oxygenates the local substrate cell. The shell base follows
# the sculpted surface instead of the nominal depth of a flat tank.

class_name TrumpetSnail
extends Node3D

const ColonyMind = preload("res://scripts/colony_mind.gd")


const SHELL_HEIGHT: float = 0.18
const SHELL_BASE_RADIUS: float = 0.05
const SHELL_SEGMENTS: int = 3
const SURFACE_EMERGE_DEPTH: float = 0.012
const BURIED_EMERGE_DEPTH: float = 0.165
const CRAWL_SPEED: float = 0.05
const REJITTER_INTERVAL_MIN: float = 4.0
const REJITTER_INTERVAL_MAX: float = 9.0
const LIFESPAN_S: float = 360.0


var sim: Node = null
var substrate_top_y: float = 0.0
var _depth: float = SURFACE_EMERGE_DEPTH
var _age: float = 0.0
var _drift: Vector3 = Vector3.ZERO
var _drift_target: Vector3 = Vector3.ZERO
var _next_jitter_t: float = 0.0
var _segments: Array[MeshInstance3D] = []
var _is_emerged: bool = false
var striped: bool = false
var long_snout: bool = false


func _ready() -> void:
	add_to_group("trumpet_snails")
	# Build a tapering spiral shell — three small voxel segments stacked
	# with diminishing size + a slight curl so the silhouette reads as
	# a tube snail rather than a stacked tower.
	var shell_palette: Array = [
		Color8(150, 122, 84),
		Color8(170, 142, 102),
		Color8(190, 162, 122),
	]
	if striped:
		shell_palette = [Color8(228, 186, 48), Color8(48, 28, 16), Color8(210, 160, 36)]
	elif long_snout:
		shell_palette = [Color8(36, 30, 24), Color8(48, 40, 32), Color8(28, 24, 20)]
	for i in SHELL_SEGMENTS:
		var t: float = float(i) / float(maxi(1, SHELL_SEGMENTS - 1))
		var radius: float = lerpf(SHELL_BASE_RADIUS, SHELL_BASE_RADIUS * 0.35, t)
		var seg := MeshInstance3D.new()
		seg.mesh = VoxelMat.get_box(Vector3(radius * 2.0, SHELL_HEIGHT / SHELL_SEGMENTS, radius * 2.0))
		seg.material_override = VoxelMat.make_fauna(
			shell_palette[i % shell_palette.size()])
		# Slight curl to one side for the spiral look.
		seg.position = Vector3(
			sin(t * PI) * 0.012,
			(SHELL_HEIGHT / SHELL_SEGMENTS) * float(i) + (SHELL_HEIGHT / SHELL_SEGMENTS) * 0.5,
			0.0)
		add_child(seg)
		_segments.append(seg)
		if not striped:
			var flame := MeshInstance3D.new()
			var flame_col: Color = Color8(220, 140, 36) if long_snout else Color8(72, 42, 24)
			flame.mesh = VoxelMat.get_box(Vector3(radius * 0.7, 0.012, radius * 0.35))
			flame.material_override = VoxelMat.make_fauna(flame_col)
			flame.position = seg.position + Vector3(radius * 0.25, 0.0, radius * 0.94)
			add_child(flame)
	if long_snout:
		var body := MeshInstance3D.new()
		body.mesh = VoxelMat.get_box(Vector3(0.04, 0.02, 0.03))
		body.material_override = VoxelMat.make_fauna(Color8(220, 140, 36))
		body.position = Vector3(0.064, 0.02, 0.0)
		add_child(body)
	_next_jitter_t = randf_range(REJITTER_INTERVAL_MIN, REJITTER_INTERVAL_MAX)
	_drift_target = Vector3(
		randf_range(-CRAWL_SPEED, CRAWL_SPEED),
		0.0,
		randf_range(-CRAWL_SPEED, CRAWL_SPEED))
	_drift = _drift_target


func _process(dt: float) -> void:
	var sdt: float = dt
	if sim != null:
		sdt *= float(sim.time_scale)
		if sdt <= 0.0:
			return
	_age += sdt
	if _age >= LIFESPAN_S:
		queue_free()
		return

	# Emergence cycle — surface at night, bury during the day. Real MTS
	# is photophobic; coming out at night is the easy-to-read signal.
	var dl: float = SimGate.daylight(sim, 1.0)
	# ...and by day too when the substrate collective reads bad water: MTS
	# surfacing en masse in daylight is a classic low-O2 / ammonia tell.
	_is_emerged = dl < 0.35 or ColonyMind.substrate_emerge(sim)
	var target_depth := SURFACE_EMERGE_DEPTH if _is_emerged else BURIED_EMERGE_DEPTH
	_depth = lerpf(_depth, target_depth, 1.0 - exp(-sdt * 0.6))

	# Slow crawl across substrate while emerged. Re-jitter direction
	# periodically so the snail doesn't head off the edge of the tank.
	# #267: ease into the new drift instead of snapping velocity.
	_drift = MotionEase.damp_v3(_drift, _drift_target, 1.8, sdt)
	if _is_emerged:
		position.x += _drift.x * sdt
		position.z += _drift.z * sdt
		if _drift.length_squared() > 0.00001:
			rotation.y = lerp_angle(rotation.y, atan2(-_drift.z, _drift.x), 1.0 - exp(-sdt * 2.0))
	reclamp_to_footprint()
	_next_jitter_t -= sdt
	if _next_jitter_t <= 0.0:
		_next_jitter_t = randf_range(REJITTER_INTERVAL_MIN, REJITTER_INTERVAL_MAX)
		_drift_target = Vector3(
			randf_range(-CRAWL_SPEED, CRAWL_SPEED),
			0.0,
			randf_range(-CRAWL_SPEED, CRAWL_SPEED))

	# Preserve the old mean rate (0.01 every 2.5 sim seconds) without
	# creating fertilizer or losing events on large time steps.
	if sim != null and sim.substrate != null:
		sim.substrate.add_root_oxygen_at(global_position, 0.004 * sdt)


func reclamp_to_footprint() -> void:
	var world: Node = sim.world_node() if sim is SimDriver else null
	var p := global_position
	var bounded := SimGate.clamp_xyz_in_tank(world, p, 0.12)
	if not is_equal_approx(bounded.x, p.x):
		_drift_target.x = absf(_drift_target.x) * signf(bounded.x - p.x)
	if not is_equal_approx(bounded.z, p.z):
		_drift_target.z = absf(_drift_target.z) * signf(bounded.z - p.z)
	var bed := SimGate.column_surface_y(world, bounded.x, bounded.z, substrate_top_y)
	# Generic clamping lifts fauna above the floor. Only use its XZ here.
	global_position = Vector3(bounded.x, bed - _depth, bounded.z)


func to_save_dict() -> Dictionary:
	return {
		"pos": SaveHelpers.vec3_to_array(global_position),
		"age": _age,
		"depth": _depth,
		"striped": striped,
		"long_snout": long_snout,
	}


func apply_save_dict(d: Dictionary) -> void:
	_age = float(d.get("age", 0.0))
	_depth = clampf(float(d.get("depth", SURFACE_EMERGE_DEPTH)), SURFACE_EMERGE_DEPTH, BURIED_EMERGE_DEPTH)
	striped = bool(d.get("striped", false))
	long_snout = bool(d.get("long_snout", false))
