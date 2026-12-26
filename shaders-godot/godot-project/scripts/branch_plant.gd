# A branching plant. Extends Plant by occasionally spawning side branches
# at angles as it grows taller. Branches are themselves Plant nodes (smaller
# max_height, slower growth) attached as children, so they're still tickable,
# nibble-able, and follow all the same chemistry rules.
#
# Growth pattern is L-system inspired: every N voxels along the main stem,
# probabilistically spawn a side shoot rotated by branch_angle around the
# vertical axis. Branches branch again at lower probability, capped by
# depth so the tree doesn't explode.

extends Plant
class_name BranchPlant

@export var branch_chance: float = 0.35    # per-voxel chance to fork
@export var branch_interval: int = 3       # min stem voxels between branches
@export var branch_angle_deg: float = 35.0
@export var branch_depth: int = 0          # increments per generation; capped
@export var max_branch_depth: int = 2

var _last_branch_at: int = -99
var _branches: Array[BranchPlant] = []
var ls_axiom: String = ""
var ls_rule_f: String = ""
var _ls_program: String = ""
var _ls_cursor: int = 0
var _ls_yaw: float = 0.0
var _ls_stack: Array[float] = []
var _ls_voxels: int = 0
var crown_fill: float = 0.0
var _attraction_points: Array[Vector3] = []
const LS_MAX_SYMBOLS: int = 256
const LS_MAX_DEPTH: int = 4
const LS_MAX_STACK: int = 8
const LS_MAX_VOXELS: int = 96
const LS_COMMANDS_PER_GROWTH: int = 16
const MAX_ATTRACTION_POINTS: int = 24


# A fern internode carries offset pinnae. Bake the stem and both blades
# into the same unit cell so trimming, regrowth and sway move them together.
static var _frond_mesh: ArrayMesh


func _ensure_stem_batch() -> VoxelBatch:
	var batch := super._ensure_stem_batch()
	if leaf_form != "column" or batch.mmi.multimesh.mesh == _frond_mesh:
		return batch
	if _frond_mesh == null:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.append_from(VoxelMat.get_box(Vector3(0.48, 1.0, 0.45)), 0, Transform3D.IDENTITY)
		var blade := VoxelMat.get_box(Vector3(0.40, 0.14, 0.24))
		for side: float in [-1.0, 1.0]:
			var slope := Basis(Vector3.BACK, side * 0.56)
			var base := Vector3(side * 0.29, side * 0.17, side * 0.09)
			surface.append_from(blade, 0, Transform3D(slope, base))
		_frond_mesh = surface.commit()
	batch.mmi.multimesh.mesh = _frond_mesh
	return batch


func init(initial_height: int = 1, params: Dictionary = {}) -> void:
	branch_angle_deg = float(params.get("ls_angle", params.get("branch_angle_deg", branch_angle_deg)))
	max_branch_depth = int(params.get("ls_depth", params.get("max_branch_depth", max_branch_depth)))
	branch_chance = clampf(float(params.get("ls_ratio", branch_chance)), 0.1, 0.9)
	ls_axiom = String(params.get("ls_axiom", ""))
	ls_rule_f = String(params.get("ls_rule_f", ""))
	crown_fill = clampf(float(params.get("crown_fill", 0.0)), 0.0, 1.0)
	monocarpic = true
	emergent_growth = true
	super.init(initial_height, params)
	if ls_axiom != "":
		_ls_program = _derive_lsystem(ls_axiom, ls_rule_f, max_branch_depth)
	_build_attraction_points()


func _grow_one() -> bool:
	_steer_to_attraction()
	if ls_axiom != "":
		return _grow_lsystem_increment()
	# Grow a stem voxel like the parent class does, then maybe spawn a branch.
	var grew: bool = super._grow_one()
	if not grew:
		return false
	# PA-C06: depth from ls_depth (max_branch_depth); chance from ls_ratio
	# composed with genome branch_prob; angle jitter applied in _spawn_branch.
	if branch_depth < maxi(0, max_branch_depth) \
			and current_height >= _last_branch_at + branch_interval \
			and current_height >= 2 \
			and randf() < _effective_branch_chance() \
			and not _auxin_blocks_spawn_branch():
		_spawn_branch()
		_last_branch_at = current_height
	return true


# Compose probabilistic fork chance (ls_ratio → branch_chance) with genome
# branch_prob. Default branch_prob=0 leaves legacy chance unchanged.
func _effective_branch_chance() -> float:
	if branch_prob <= 0.0:
		return branch_chance
	return clampf(branch_chance * lerpf(0.55, 1.35, branch_prob), 0.05, 0.95)


# NATURALISM #5 — ±15% around ls_angle / branch_angle_deg via asymmetry_seed.
func _branch_angle_jittered(key: int = 0) -> float:
	var base: float = clampf(branch_angle_deg if branch_angle_deg > 0.0 else ls_angle,
		15.0, 55.0)
	var h: int = (asymmetry_seed ^ ((key + branch_depth * 97) * 2654435761)) & 0x7FFFFFFF
	var u: float = float(h % 2000) / 1000.0 - 1.0
	return clampf(base * (1.0 + u * 0.15), 10.0, 70.0)


func _build_attraction_points() -> void:
	_attraction_points.clear()
	if crown_fill <= 0.0:
		return
	var count: int = clampi(int(round(crown_fill * float(MAX_ATTRACTION_POINTS))), 1, MAX_ATTRACTION_POINTS)
	var rng := RandomNumberGenerator.new()
	rng.seed = asymmetry_seed
	for i in count:
		var angle: float = float(i) * 2.399963 + rng.randf_range(-0.2, 0.2)
		var radius: float = VOXEL_SIZE * rng.randf_range(1.5, 4.5)
		var y: float = VOXEL_SIZE * rng.randf_range(2.0, float(maxi(3, max_height)))
		_attraction_points.append(Vector3(cos(angle) * radius, y, sin(angle) * radius))


func _steer_to_attraction() -> void:
	if _attraction_points.is_empty():
		return
	var tip := Vector3(0.0, _get_stem_top(), 0.0)
	var best_i: int = 0
	var best_d: float = INF
	for i in _attraction_points.size():
		var d: float = tip.distance_squared_to(_attraction_points[i])
		if d < best_d:
			best_d = d
			best_i = i
	var target: Vector3 = _attraction_points[best_i]
	_ls_yaw = atan2(target.z - tip.z, target.x - tip.x)
	if best_d <= VOXEL_SIZE * VOXEL_SIZE * 2.25:
		_attraction_points.remove_at(best_i)


func _derive_lsystem(axiom: String, rule_f: String, depth: int) -> String:
	var clean_rule: String = _sanitize_symbols(rule_f)
	var program: String = _sanitize_symbols(axiom).substr(0, LS_MAX_SYMBOLS)
	for _i in mini(depth, LS_MAX_DEPTH):
		var next: String = ""
		for ch in program:
			next += clean_rule if ch == "F" and clean_rule != "" else ch
			if next.length() >= LS_MAX_SYMBOLS:
				break
		program = next.substr(0, LS_MAX_SYMBOLS)
	return program


func _sanitize_symbols(source: String) -> String:
	var out: String = ""
	for ch in source:
		if ch in ["F", "+", "-", "[", "]"]:
			out += ch
	return out


func _grow_lsystem_increment() -> bool:
	if _ls_program == "":
		_ls_program = _derive_lsystem(ls_axiom, ls_rule_f, max_branch_depth)
	var commands: int = 0
	while _ls_cursor < _ls_program.length() and commands < LS_COMMANDS_PER_GROWTH:
		var command: String = _ls_program[_ls_cursor]
		_ls_cursor += 1
		commands += 1
		match command:
			"F":
				if _ls_voxels >= LS_MAX_VOXELS:
					return false
				var grew: bool = super._grow_one()
				if grew:
					_ls_voxels += 1
					rotation.y = _ls_yaw
				return grew
			"+":
				_ls_yaw += deg_to_rad(_branch_angle_jittered(_ls_cursor + 3))
			"-":
				_ls_yaw -= deg_to_rad(_branch_angle_jittered(_ls_cursor + 5))
			"[":
				if _ls_stack.size() < LS_MAX_STACK:
					_ls_stack.append(_ls_yaw)
			"]":
				if not _ls_stack.is_empty():
					_ls_yaw = _ls_stack.pop_back()
	return false


# PA-B01 / I24.c — when auxin_dominance is opted in, near-tip polar auxin
# suppresses L-system / interval forks the same way stem laterals are gated.
# Stem aquatics (Rotala/Ludwigia) stay on Plant+PlantSkeleton, not here.
func _auxin_blocks_spawn_branch() -> bool:
	if auxin_dominance <= 0.0:
		return false
	var tip: int = maxi(0, current_height - 1)
	return _auxin_suppresses_lateral(tip)


func _spawn_branch() -> void:
	# Spawn a child BranchPlant tilted at jittered ls_angle around a random
	# Y rotation off the current top voxel. It grows independently with a
	# shorter max height than the parent. Depth + decaying chance = #18.
	var child := BranchPlant.new()
	add_child(child)
	# Local position: at the top of our current stem.
	child.position = Vector3(0, current_height * VOXEL_SIZE, 0)
	# Random horizontal direction; takeoff from genome angle ±15% (#5).
	var yaw_rad: float = randf() * TAU
	var ang_deg: float = _branch_angle_jittered(current_height + _branches.size())
	child.rotation.y = yaw_rad
	child.rotation.z = deg_to_rad(ang_deg) * (1.0 if randf() < 0.5 else -1.0)
	# Children grow smaller, slower, with strictly decaying branch chance.
	var child_max: int = maxi(2, max_height - current_height - branch_depth * 2)
	var child_depth: int = branch_depth + 1
	var child_chance: float = branch_chance * 0.55
	if branch_prob > 0.0:
		child_chance *= lerpf(0.7, 1.0, branch_prob)
	child.ramp_override = ramp_override
	child.water_surface_y = water_surface_y
	child.generation = generation  # branches are part of the same plant
	child.branch_depth = child_depth
	child.branch_chance = child_chance
	var child_branch_prob: float = branch_prob * 0.55 if branch_prob > 0.0 else 0.0
	child.init(0, {
		"max_height": child_max,
		"growth_rate": growth_rate * 0.9,
		"sway_amplitude": sway_amplitude * 1.2,    # branches sway more
		"ls_angle": ls_angle,
		"ls_depth": ls_depth,
		"ls_ratio": ls_ratio,
		"branch_prob": child_branch_prob,
		"asymmetry_seed": asymmetry_seed ^ (0xA5A5 + child_depth * 131),
		"auxin_dominance": auxin_dominance,
	})
	_branches.append(child)


func _save_kind() -> String:
	return "branch_plant"


func to_save_dict() -> Dictionary:
	var d: Dictionary = super.to_save_dict()
	d["branch_chance"] = branch_chance
	d["branch_interval"] = branch_interval
	d["branch_angle_deg"] = branch_angle_deg
	d["branch_depth"] = branch_depth
	d["max_branch_depth"] = max_branch_depth
	d["ls_axiom"] = ls_axiom
	d["ls_rule_f"] = ls_rule_f
	d["_ls_program"] = _ls_program
	d["_ls_cursor"] = _ls_cursor
	d["_ls_voxels"] = _ls_voxels
	d["crown_fill"] = crown_fill
	d["_last_branch_at"] = _last_branch_at
	# Recursively save children branches. Each is itself a BranchPlant.
	var kids: Array = []
	for b in _branches:
		if is_instance_valid(b):
			# Children store local position relative to parent (already in
			# the saved global_position field of to_save_dict).
			kids.append(b.to_save_dict())
	d["children"] = kids
	return d


func apply_save_dict(d: Dictionary) -> void:
	branch_chance = float(d.get("branch_chance", branch_chance))
	branch_interval = int(d.get("branch_interval", branch_interval))
	branch_angle_deg = float(d.get("branch_angle_deg", branch_angle_deg))
	branch_depth = int(d.get("branch_depth", branch_depth))
	max_branch_depth = int(d.get("max_branch_depth", max_branch_depth))
	ls_axiom = String(d.get("ls_axiom", ""))
	ls_rule_f = String(d.get("ls_rule_f", ""))
	crown_fill = clampf(float(d.get("crown_fill", 0.0)), 0.0, 1.0)
	_last_branch_at = int(d.get("_last_branch_at", -99))
	super.apply_save_dict(d)
	_ls_program = String(d.get("_ls_program", _derive_lsystem(ls_axiom, ls_rule_f, max_branch_depth)))
	_ls_cursor = clampi(int(d.get("_ls_cursor", 0)), 0, _ls_program.length())
	_ls_voxels = clampi(int(d.get("_ls_voxels", current_height)), 0, LS_MAX_VOXELS)
	# Rebuild children. Each child was added as a Node3D child of self with
	# a local position; we restore the same structure by add_child'ing a
	# new BranchPlant, setting its position from the saved global_position
	# (converted to local), then recursing into apply_save_dict.
	var kids: Array = d.get("children", [])
	for kd in kids:
		if not (kd is Dictionary):
			continue
		var child := BranchPlant.new()
		add_child(child)
		var saved_pos: Vector3 = SaveHelpers.array_to_vec3(kd.get("pos", []), Vector3.ZERO)
		# Children's saved_pos was global at save time. Convert to local.
		child.global_position = saved_pos
		child.apply_save_dict(kd)
		_branches.append(child)


func biomass() -> int:
	# A branching plant's total biomass = main stem + all branches recursively.
	# This matters because shrimp + fish gate plant nibbling on a minimum
	# biomass threshold; the whole tree counts as one biomass pool.
	var total: int = current_height
	for b in _branches:
		if is_instance_valid(b):
			total += b.biomass()
	return total


# Nibble prioritizes the outermost branches to simulate natural grazing.
# It delegates the bite to the heaviest valid branch. Only if no valid
# branches remain will the main stem itself be eaten. This prevents the
# whole tree from being felled like a beaver chewed the trunk!
func nibble(amount: int) -> int:
	var valid_branches: Array[BranchPlant] = []
	for b in _branches:
		if is_instance_valid(b) and b.biomass() > 0:
			valid_branches.append(b)
			
	if valid_branches.size() > 0:
		var heaviest: BranchPlant = valid_branches[0]
		for b in valid_branches:
			if b.biomass() > heaviest.biomass():
				heaviest = b
		return heaviest.nibble(amount)
	
	# Fall through to base behavior only if no valid branches are left.
	return super.nibble(amount)


func _on_death() -> void:
	# When a branching plant dies, it returns nutrients proportional to
	# its total biomass, not just the root mass. This prevents massive
	# nutrient loss when a complex tree is killed.
	var total_mass: int = biomass()
	var sim_driver: Node = _find_sim()
	if sim_driver != null and sim_driver.substrate != null:
		# A base plant returns 0.35. We add ~0.05 per voxel of total biomass.
		sim_driver.substrate.add_at(global_position, 0.35 + float(total_mass) * 0.05)


func get_seed_config() -> Dictionary:
	var cfg: Dictionary = super.get_seed_config()
	cfg["branch_chance"] = branch_chance
	cfg["branch_interval"] = branch_interval
	cfg["branch_angle_deg"] = branch_angle_deg
	return cfg
