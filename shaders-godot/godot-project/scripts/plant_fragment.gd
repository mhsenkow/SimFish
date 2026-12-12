# Drifting stem fragment — roots when it settles on viable substrate.
extends Node3D
class_name PlantFragment

signal finished(fragment: PlantFragment)

const VOXEL_SIZE: float = 0.32
const ROOT_TIME_S: float = 8.0
const DRIFT_DECAY: float = 0.12

var genome: Dictionary = {}
var ramp_override: Array = []
var biomass_units: int = 2
var _age: float = 0.0
var _rooting: bool = false
var _root_timer: float = 0.0
var _velocity: Vector3 = Vector3.ZERO
var _mesh: MeshInstance3D = null


func init(from_pos: Vector3, g: Dictionary, ramp: Array, units: int,
		velocity: Vector3) -> void:
	visible = true
	global_position = from_pos
	genome = g.duplicate(true)
	ramp_override = ramp.duplicate()
	biomass_units = maxi(1, units)
	_velocity = velocity
	_build_mesh()


func _build_mesh() -> void:
	if _mesh != null and is_instance_valid(_mesh):
		_mesh.free()
	var c: Color = Color8(44, 90, 48)
	if ramp_override.size() >= 3:
		c = ramp_override[2]
	var leaf_c: Color = ramp_override[3] if ramp_override.size() >= 4 else c.lightened(0.12)
	# Slender stem cutting with two opposite angled leaves so drifting trimmings
	# read as real plant sprigs rather than lone tumbling blocks.
	_mesh = MeshInstance3D.new()
	_mesh.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.16, VOXEL_SIZE * 0.72, VOXEL_SIZE * 0.16))
	_mesh.material_override = VoxelMat.make_foliage(c.darkened(0.10))
	add_child(_mesh)
	for side in [-1.0, 1.0]:
		var blade := MeshInstance3D.new()
		blade.mesh = VoxelMat.get_box(Vector3(VOXEL_SIZE * 0.54, VOXEL_SIZE * 0.08, VOXEL_SIZE * 0.24))
		blade.material_override = VoxelMat.make_foliage(leaf_c)
		blade.position = Vector3(side * VOXEL_SIZE * 0.24, side * VOXEL_SIZE * 0.10, 0.0)
		blade.rotation = Vector3(0.12 * side, side * 0.25, side * 0.42)
		_mesh.add_child(blade)


func tick(dt: float, sim: SimDriver, world: Node) -> void:
	_age += dt
	# Naturalism #201 — fragments ride the same flow field as foliage/floaters.
	if world != null:
		var flow: Vector3 = PlantEcology.flow_at(world, global_position)
		_velocity += flow * dt * 0.55
	_velocity *= 1.0 - DRIFT_DECAY * dt
	global_position += _velocity * dt
	# Slow tumble while drifting.
	rotation.y += dt * 0.35
	rotation.x += dt * 0.12
	# Sink slowly
	global_position.y = maxf(0.2, global_position.y - dt * 0.08)
	if world != null and world.has_method("clamp_to_tank"):
		global_position = world.clamp_to_tank(global_position)
	if not _rooting:
		if _velocity.length() < 0.04 and global_position.y < 1.2:
			_rooting = true
			_root_timer = 0.0
	else:
		_root_timer += dt
		if _root_timer >= ROOT_TIME_S:
			_try_root(sim, world)


func _try_root(sim: SimDriver, world: Node) -> void:
	if sim == null or world == null:
		_finish()
		return
	if sim.substrate == null:
		_finish()
		return
	var n: float = sim.substrate.get_at(global_position)
	if n < SubstrateGrid.NUTRIENT_BASELINE + 0.06:
		_finish()
		return
	if world.has_method("spawn_seedling"):
		# Naturalism #361 — clonal rooting uses fragment-strength mutation.
		var cfg: Dictionary = PlantGenome.mutate(genome, PlantGenome.REPRO_FRAGMENT)
		cfg["generation"] = int(genome.get("generation", 0)) + 1
		cfg["parent_lineage"] = String(genome.get("plant_name",
			genome.get("parent_lineage", "Fragment")))
		# Clonal spread obeys the plant ceiling like runners do.
		cfg["autonomous_spread"] = true
		world.spawn_seedling(global_position, ramp_override, int(cfg.generation), cfg)
	_finish()


func _finish() -> void:
	if finished.get_connections().is_empty():
		queue_free()
	else:
		finished.emit(self)


func reset_for_pool() -> void:
	genome.clear()
	ramp_override.clear()
	biomass_units = 2
	_age = 0.0
	_rooting = false
	_root_timer = 0.0
	_velocity = Vector3.ZERO
	position = Vector3.ZERO
	rotation = Vector3.ZERO
	scale = Vector3.ONE
	visible = false
	if _mesh != null and is_instance_valid(_mesh):
		_mesh.free()
	_mesh = null


func to_save_dict() -> Dictionary:
	return {
		"pos": SaveHelpers.vec3_to_array(global_position),
		"velocity": SaveHelpers.vec3_to_array(_velocity),
		"genome": genome,
		"ramp": SaveHelpers.colors_to_array(ramp_override),
		"biomass_units": biomass_units,
		"age": _age,
		"rooting": _rooting,
		"root_timer": _root_timer,
	}


func apply_save_dict(d: Dictionary) -> void:
	global_position = SaveHelpers.array_to_vec3(d.get("pos", [0, 0, 0]))
	_velocity = SaveHelpers.array_to_vec3(d.get("velocity", [0, 0, 0]))
	genome = d.get("genome", {})
	ramp_override = SaveHelpers.array_to_colors(d.get("ramp", []))
	biomass_units = int(d.get("biomass_units", 2))
	_age = float(d.get("age", 0.0))
	_rooting = not not d.get("rooting", false)
	_root_timer = float(d.get("root_timer", 0.0))
	_build_mesh()
