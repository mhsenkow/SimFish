# Procedural 3D meshes for the aquascape object library (first-pass shapes).
class_name AquascapeObjectMeshes
extends RefCounted

const _StoneKinds = preload("res://scripts/stone_kinds.gd")

static func footprint(id: String, params: Dictionary = {}) -> Vector3:
	match id:
		"castle":
			var h: int = clampi(int(params.get("height", 7)), 4, 10)
			return Vector3(1.8, float(h) * 0.38 + 0.35, 1.8)
		"shipwreck":
			return Vector3(2.4, 0.85, 1.2)
		"treasure":
			return Vector3(0.75, 0.55, 0.55)
		"arch", "cave_mouth":
			return Vector3(1.6, 1.35, 0.55)
		"torii":
			return Vector3(1.7, 1.45, 0.35)
		"ruin_column":
			return Vector3(0.55, 1.55, 0.55)
		"pebble":
			return Vector3(0.55, 0.28, 0.55)
		"boulder":
			return Vector3(1.05, 0.75, 1.05)
		"amphora":
			return Vector3(0.55, 1.05, 0.55)
		"crystal_spire":
			return Vector3(0.45, 1.65, 0.45)
		"anchor":
			return Vector3(0.85, 0.95, 0.85)
		"pumpkin", "gift_box":
			return Vector3(0.75, 0.75, 0.75)
		"blossom_tree":
			return Vector3(0.95, 1.15, 0.95)
		"clay_pot":
			return Vector3(0.85, 0.65, 0.95)
		"coconut_hut":
			return Vector3(0.85, 0.58, 0.85)
		"pleco_cave":
			return Vector3(0.68, 0.48, 1.15)
		"shrimp_tubes":
			return Vector3(0.65, 0.45, 0.65)
		"hollow_log":
			return Vector3(1.85, 0.68, 0.72)
		"cholla_wood":
			return Vector3(1.25, 0.36, 0.36)
		"slate_cave":
			return Vector3(1.65, 0.75, 1.05)
		"dragon_spire":
			return Vector3(0.95, 1.75, 0.85)
		"leaf_pile":
			return Vector3(1.10, 0.14, 0.95)
		"bronze_snail":
			return Vector3(1.26, 0.97, 0.56)
		"porcelain_crane":
			return Vector3(1.28, 1.67, 0.50)
		"lotus_lamp":
			return Vector3(1.14, 0.60, 1.14)
		"stone_lantern":
			return Vector3(0.75, 1.45, 0.75)
		"buddha_statue":
			return Vector3(0.88, 1.25, 0.78)
		"coral_arch":
			return Vector3(1.75, 1.25, 0.65)
		"spiderwood":
			return Vector3(1.80, 1.45, 1.20)
		"seiryu_stone":
			return Vector3(1.25, 1.35, 0.90)
		"mopani_stump":
			return Vector3(1.40, 0.78, 0.92)
		"moss_ball":
			return Vector3(0.46, 0.44, 0.46)
		"sponge_filter":
			return Vector3(0.54, 1.15, 0.54)
		"betta_hammock":
			return Vector3(0.72, 1.10, 0.52)
		"feeding_dish":
			return Vector3(0.78, 0.16, 0.78)
		"catappa_bark":
			return Vector3(1.15, 0.42, 0.52)
		"bonsai_tree":
			return Vector3(1.55, 1.45, 1.10)
		"shell_bed":
			return Vector3(1.15, 0.34, 0.95)
		"glass_lily_pipe":
			return Vector3(0.56, 1.25, 0.44)
		"heater_tube":
			return Vector3(0.28, 1.32, 0.28)
		"sand_castle":
			return Vector3(1.15, 1.48, 1.05)
		"emerald_horse":
			return Vector3(0.72, 1.65, 1.05)
		"rocket_lava_lamp":
			return Vector3(0.95, 1.85, 0.95)
		_:
			return Vector3(0.8, 0.8, 0.8)


static func spawn(id: String, params: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "AquaObject_%s" % id
	match id:
		"boulder":
			_boulder(root, params)
		"pebble":
			_pebble(root, params)
		"arch":
			_arch(root)
		"torii":
			_torii(root)
		"castle":
			_castle(root, params)
		"treasure":
			_treasure(root)
		"shipwreck":
			_shipwreck(root)
		"ruin_column":
			_ruin_column(root)
		"cave_mouth":
			_cave_mouth(root)
		"amphora":
			_amphora(root)
		"crystal_spire":
			_crystal_spire(root)
		"anchor":
			_anchor(root)
		"pumpkin":
			_pumpkin(root)
		"gift_box":
			_gift_box(root)
		"blossom_tree":
			_blossom_tree(root)
		"clay_pot":
			_clay_pot(root)
		"coconut_hut":
			_coconut_hut(root)
		"pleco_cave":
			_pleco_cave(root)
		"shrimp_tubes":
			_shrimp_tubes(root)
		"hollow_log":
			_hollow_log(root)
		"cholla_wood":
			_cholla_wood(root)
		"slate_cave":
			_slate_cave(root)
		"dragon_spire":
			_dragon_spire(root)
		"leaf_pile":
			_leaf_pile(root)
		"stone_lantern":
			_stone_lantern(root)
		"bronze_snail":
			_bronze_snail(root)
		"porcelain_crane":
			_porcelain_crane(root)
		"lotus_lamp":
			_lotus_lamp(root)
		"buddha_statue":
			_buddha_statue(root)
		"coral_arch":
			_coral_arch(root)
		"spiderwood":
			_spiderwood(root)
		"seiryu_stone":
			_seiryu_stone(root)
		"mopani_stump":
			_mopani_stump(root)
		"moss_ball":
			_moss_ball(root)
		"sponge_filter":
			_sponge_filter(root)
		"betta_hammock":
			_betta_hammock(root)
		"feeding_dish":
			_feeding_dish(root)
		"catappa_bark":
			_catappa_bark(root)
		"bonsai_tree":
			_bonsai_tree(root)
		"shell_bed":
			_shell_bed(root)
		"glass_lily_pipe":
			_glass_lily_pipe(root)
		"heater_tube":
			_heater_tube(root)
		"sand_castle":
			_sand_castle(root)
		"emerald_horse":
			_emerald_horse(root)
		"rocket_lava_lamp":
			_rocket_lava_lamp(root)
		_:
			_box(root, Vector3(0.6, 0.6, 0.6), Vector3(0, 0.3, 0), Color8(120, 115, 125))
	return root


static func _mat(color: Color) -> Material:
	return VoxelMat.make(color)


static func _glass(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := _box(parent, size, pos, color)
	mi.material_override = VoxelMat.make_translucent(color)
	return mi


static func _glow_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, energy: float = 0.85) -> MeshInstance3D:
	var mi := _box(parent, size, pos, color)
	var sm := StandardMaterial3D.new()
	sm.albedo_color = color
	sm.emission_enabled = true
	sm.emission = color
	sm.emission_energy_multiplier = energy
	sm.roughness = 0.45
	mi.material_override = sm
	return mi


static func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(color)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _kind_color(kind_id: String, slot: int) -> Color:
	var kind: Dictionary = _StoneKinds.KINDS.get(kind_id, _StoneKinds.KINDS["grey_ridge"])
	var ramp: Array = kind.get("ramp", [])
	if ramp.is_empty():
		return Color8(100, 95, 105)
	return ramp[posmod(slot, ramp.size())]


static func _boulder(parent: Node3D, params: Dictionary) -> void:
	var kind_id: String = String(params.get("stone_kind", "grey_ridge"))
	var body: Vector3 = _StoneKinds.apply_shape(kind_id, Vector3(0.95, 0.55, 0.85))
	var cap: Vector3 = _StoneKinds.apply_shape(kind_id, Vector3(0.62, 0.4, 0.55))
	_box(parent, body, Vector3(0, body.y * 0.5, 0), _kind_color(kind_id, 0))
	_box(parent, cap, Vector3(0.18, body.y * 0.72, 0.08), _kind_color(kind_id, 1))
	_box(parent, cap * 0.55, Vector3(-0.16, body.y * 0.4, -0.08), _kind_color(kind_id, 2))


static func _pebble(parent: Node3D, params: Dictionary) -> void:
	var kind_id: String = String(params.get("stone_kind", "river"))
	var sizes: Array[Vector3] = [
		Vector3(0.42, 0.2, 0.36),
		Vector3(0.26, 0.14, 0.22),
		Vector3(0.15, 0.09, 0.13),
	]
	var spots: Array[Vector3] = [Vector3(0, 0.1, 0), Vector3(0.2, 0.07, 0.08), Vector3(-0.16, 0.05, -0.06)]
	for i in sizes.size():
		var sz: Vector3 = _StoneKinds.apply_shape(kind_id, sizes[i])
		_box(parent, sz, spots[i], _kind_color(kind_id, i))


static func _arch(parent: Node3D) -> void:
	var rock := Color8(110, 105, 115)
	var moss := Color8(62, 112, 58)
	_box(parent, Vector3(0.32, 1.2, 0.42), Vector3(-0.78, 0.6, 0), rock)
	_box(parent, Vector3(0.32, 1.2, 0.42), Vector3(0.78, 0.6, 0), rock)
	_box(parent, Vector3(1.7, 0.26, 0.42), Vector3(0, 1.18, 0), rock.lightened(0.05))
	_box(parent, Vector3(0.7, 0.12, 0.36), Vector3(0, 1.34, 0), moss)
	_box(parent, Vector3(0.9, 0.16, 0.5), Vector3(0, 0.08, 0), Color8(22, 26, 32))


static func _torii(parent: Node3D) -> void:
	var red := Color8(204, 36, 28)
	var cap := Color8(36, 24, 18)
	var weathered := Color8(92, 48, 36)
	_box(parent, Vector3(0.22, 1.05, 0.22), Vector3(-0.72, 0.62, 0), red)
	_box(parent, Vector3(0.22, 1.05, 0.22), Vector3(0.72, 0.62, 0), red)
	_box(parent, Vector3(0.28, 0.14, 0.28), Vector3(-0.72, 0.08, 0), weathered)
	_box(parent, Vector3(0.28, 0.14, 0.28), Vector3(0.72, 0.08, 0), weathered)
	_box(parent, Vector3(1.65, 0.14, 0.28), Vector3(0, 1.12, 0), red)
	_box(parent, Vector3(1.85, 0.1, 0.34), Vector3(0, 1.24, 0), cap)
	_box(parent, Vector3(0.3, 0.1, 0.3), Vector3(-0.72, 1.22, 0), cap)
	_box(parent, Vector3(0.3, 0.1, 0.3), Vector3(0.72, 1.22, 0), cap)


static func _castle(parent: Node3D, params: Dictionary) -> void:
	var towers: int = clampi(int(params.get("towers", 4)), 2, 6)
	var height: int = clampi(int(params.get("height", 7)), 4, 10)
	var stone := Color8(186, 180, 168)
	var dark := Color8(42, 40, 48)
	var moss := Color8(70, 118, 62)
	var lit := Color8(255, 214, 110)
	var wall_h: float = minf(1.35, float(height) * 0.18 + 0.55)
	_box(parent, Vector3(1.55, wall_h, 1.55), Vector3(0, wall_h * 0.5, 0), stone)
	_box(parent, Vector3(1.35, 0.12, 1.35), Vector3(0, 0.06, 0), dark)
	_box(parent, Vector3(0.16, 0.22, 0.06), Vector3(0.2, wall_h * 0.55, 0.76), dark)
	_box(parent, Vector3(0.16, 0.22, 0.06), Vector3(-0.35, wall_h * 0.55, 0.76), lit)
	_box(parent, Vector3(0.4, 0.1, 0.28), Vector3(0.45, wall_h * 0.92, 0.55), moss)
	var tower_positions: Array = []
	if towers <= 4:
		tower_positions = [
			Vector3(-0.72, 0, -0.72), Vector3(0.72, 0, -0.72),
			Vector3(-0.72, 0, 0.72), Vector3(0.72, 0, 0.72),
		]
	else:
		for a in range(towers):
			var ang: float = TAU * float(a) / float(towers)
			tower_positions.append(Vector3(cos(ang) * 0.72, 0, sin(ang) * 0.72))
	var tower_h: float = float(height) * 0.38
	for tp in tower_positions:
		_box(parent, Vector3(0.28, tower_h, 0.28), Vector3(tp.x, tower_h * 0.5 + wall_h * 0.15, tp.z), stone)
		_box(parent, Vector3(0.22, 0.18, 0.22), Vector3(tp.x, tower_h + wall_h * 0.15 + 0.09, tp.z), stone.lightened(0.08))


static func _treasure(parent: Node3D) -> void:
	var wood := Color8(92, 58, 32)
	var gold := Color8(240, 210, 90)
	_box(parent, Vector3(0.62, 0.32, 0.48), Vector3(0, 0.16, 0), wood)
	_box(parent, Vector3(0.68, 0.14, 0.52), Vector3(0, 0.39, 0), wood.darkened(0.08))
	_box(parent, Vector3(0.08, 0.08, 0.08), Vector3(0.16, 0.5, 0.1), gold)
	_box(parent, Vector3(0.06, 0.06, 0.06), Vector3(-0.12, 0.46, -0.08), gold.lightened(0.15))
	_box(parent, Vector3(0.05, 0.05, 0.05), Vector3(0.04, 0.52, 0.14), Color8(255, 236, 160))


static func _shipwreck(parent: Node3D) -> void:
	var hull := Color8(48, 32, 22)
	var rib := Color8(70, 48, 32)
	_box(parent, Vector3(2.1, 0.28, 0.7), Vector3(0, 0.14, 0), hull)
	_box(parent, Vector3(0.08, 0.55, 0.08), Vector3(-0.7, 0.4, 0.22), rib)
	_box(parent, Vector3(0.08, 0.38, 0.08), Vector3(-0.35, 0.32, -0.2), rib)
	_box(parent, Vector3(0.08, 0.22, 0.08), Vector3(0.15, 0.24, 0.18), rib.darkened(0.1))
	_box(parent, Vector3(0.16, 0.16, 0.08), Vector3(0.72, 0.32, 0.28), Color8(170, 210, 245))


static func _ruin_column(parent: Node3D) -> void:
	var stone := Color8(176, 170, 158)
	var algae := Color8(58, 110, 62)
	_box(parent, Vector3(0.22, 1.15, 0.22), Vector3(0, 0.58, 0), stone)
	for i in 4:
		var ang: float = TAU * float(i) / 4.0
		_box(parent, Vector3(0.08, 1.05, 0.08),
			Vector3(cos(ang) * 0.16, 0.52, sin(ang) * 0.16), stone.darkened(0.06))
	_box(parent, Vector3(0.34, 0.16, 0.2), Vector3(0.08, 1.22, 0.04), stone.lightened(0.04))
	_box(parent, Vector3(0.36, 0.1, 0.36), Vector3(0, 0.06, 0), algae)


static func _cave_mouth(parent: Node3D) -> void:
	var rock := Color8(95, 90, 100)
	var dark := Color8(12, 16, 22)
	var rim := Color8(214, 206, 188)
	_box(parent, Vector3(0.38, 1.05, 0.48), Vector3(-0.62, 0.52, 0), rock)
	_box(parent, Vector3(0.38, 1.05, 0.48), Vector3(0.62, 0.52, 0), rock)
	_box(parent, Vector3(1.35, 0.22, 0.48), Vector3(0, 1.02, 0), rock)
	_box(parent, Vector3(0.62, 0.62, 0.28), Vector3(0, 0.42, -0.02), dark)
	_box(parent, Vector3(0.7, 0.08, 0.1), Vector3(0, 0.76, 0.16), rim)
	_box(parent, Vector3(0.08, 0.62, 0.1), Vector3(-0.32, 0.42, 0.16), rim)
	_box(parent, Vector3(0.08, 0.62, 0.1), Vector3(0.32, 0.42, 0.16), rim)


static func _amphora(parent: Node3D) -> void:
	var clay := Color8(168, 92, 58)
	var band := Color8(214, 196, 168)
	_box(parent, Vector3(0.48, 0.18, 0.48), Vector3(0, 0.09, 0), clay.darkened(0.08))
	_box(parent, Vector3(0.4, 0.32, 0.4), Vector3(0, 0.32, 0), clay)
	_box(parent, Vector3(0.42, 0.08, 0.42), Vector3(0, 0.5, 0), band)
	_box(parent, Vector3(0.26, 0.22, 0.26), Vector3(0, 0.66, 0), clay.lightened(0.04))
	_box(parent, Vector3(0.14, 0.12, 0.14), Vector3(0, 0.86, 0), Color8(28, 18, 14))


static func _crystal_spire(parent: Node3D) -> void:
	var shell := Color(0.55, 0.4, 0.85, 0.45)
	var core := Color8(230, 210, 255)
	_glass(parent, Vector3(0.34, 0.5, 0.34), Vector3(0, 0.25, 0), shell)
	_glass(parent, Vector3(0.24, 0.55, 0.24), Vector3(0.04, 0.72, 0), shell.lightened(0.1))
	_box(parent, Vector3(0.1, 0.7, 0.1), Vector3(0, 0.55, 0), core)
	_glass(parent, Vector3(0.14, 0.4, 0.14), Vector3(0, 1.2, 0), shell.lightened(0.2))


static func _anchor(parent: Node3D) -> void:
	var iron := Color8(72, 70, 74)
	var rust := Color8(168, 78, 32)
	_box(parent, Vector3(0.16, 0.7, 0.16), Vector3(0, 0.35, 0), iron)
	_box(parent, Vector3(0.08, 0.42, 0.08), Vector3(0.1, 0.4, 0), rust)
	_box(parent, Vector3(0.72, 0.12, 0.12), Vector3(0, 0.1, 0), rust.darkened(0.05))
	_box(parent, Vector3(0.12, 0.12, 0.55), Vector3(0, 0.12, 0.22), iron)
	_box(parent, Vector3(0.2, 0.1, 0.16), Vector3(0.28, 0.16, 0.08), rust)


static func _pumpkin(parent: Node3D) -> void:
	var orange := Color8(210, 102, 28)
	var glow := Color8(255, 168, 48)
	_box(parent, Vector3(0.64, 0.5, 0.64), Vector3(0, 0.26, 0), orange)
	_box(parent, Vector3(0.1, 0.1, 0.04), Vector3(-0.12, 0.32, 0.3), Color8(20, 12, 8))
	_box(parent, Vector3(0.1, 0.1, 0.04), Vector3(0.12, 0.32, 0.3), Color8(20, 12, 8))
	_box(parent, Vector3(0.22, 0.08, 0.04), Vector3(0, 0.16, 0.3), Color8(20, 12, 8))
	_box(parent, Vector3(0.18, 0.16, 0.08), Vector3(0, 0.24, 0.22), glow)
	_box(parent, Vector3(0.12, 0.16, 0.12), Vector3(0, 0.56, 0), Color8(70, 110, 42))


static func _gift_box(parent: Node3D) -> void:
	var wrap_color := Color8(176, 42, 58)
	var ribbon := Color8(230, 214, 86)
	_box(parent, Vector3(0.62, 0.4, 0.62), Vector3(0, 0.2, 0), wrap_color)
	var lid := _box(parent, Vector3(0.66, 0.16, 0.66), Vector3(0, 0.48, 0), wrap_color.lightened(0.06))
	lid.name = "Lid"
	_box(parent, Vector3(0.1, 0.58, 0.1), Vector3(0, 0.3, 0), ribbon)
	_box(parent, Vector3(0.66, 0.08, 0.1), Vector3(0, 0.48, 0), ribbon)
	parent.set_meta("opened", false)


static func open_gift(root: Node3D) -> bool:
	if root == null or bool(root.get_meta("opened", false)):
		return false
	var lid: Node = root.get_node_or_null("Lid")
	if lid is Node3D:
		var lid3: Node3D = lid as Node3D
		lid3.position.y += 0.22
		lid3.rotation.x = -0.7
	root.set_meta("opened", true)
	return true


static func _blossom_tree(parent: Node3D) -> void:
	var trunk := Color8(42, 28, 22)
	var bloom := Color8(236, 150, 186)
	_box(parent, Vector3(0.14, 0.62, 0.14), Vector3(0, 0.31, 0), trunk)
	_box(parent, Vector3(0.5, 0.28, 0.5), Vector3(0, 0.74, 0), bloom)
	_box(parent, Vector3(0.28, 0.16, 0.28), Vector3(0.16, 0.9, 0.06), bloom.lightened(0.08))
	_box(parent, Vector3(0.08, 0.06, 0.08), Vector3(0.12, 0.48, 0.1), bloom)
	_box(parent, Vector3(0.07, 0.05, 0.07), Vector3(-0.1, 0.28, -0.04), bloom.lightened(0.05))
	_box(parent, Vector3(0.06, 0.04, 0.06), Vector3(0.02, 0.12, 0.14), bloom.darkened(0.05))


static func _clay_pot(parent: Node3D) -> void:
	var clay := Color8(182, 92, 54)
	var rim := Color8(198, 108, 66)
	var dark := Color8(32, 20, 14)
	# Sideways terracotta pot half-buried in substrate.
	_box(parent, Vector3(0.14, 0.50, 0.82), Vector3(-0.32, 0.25, 0), clay)
	_box(parent, Vector3(0.14, 0.50, 0.82), Vector3(0.32, 0.25, 0), clay)
	_box(parent, Vector3(0.76, 0.14, 0.82), Vector3(0, 0.52, 0), clay.lightened(0.05))
	_box(parent, Vector3(0.56, 0.44, 0.12), Vector3(0, 0.24, -0.38), clay.darkened(0.12))
	_box(parent, Vector3(0.84, 0.16, 0.14), Vector3(0, 0.54, 0.38), rim)
	_box(parent, Vector3(0.50, 0.42, 0.55), Vector3(0, 0.22, 0.05), dark)


static func _coconut_hut(parent: Node3D) -> void:
	var shell := Color8(94, 58, 34)
	var moss := Color8(68, 124, 58)
	var dark := Color8(24, 16, 12)
	_box(parent, Vector3(0.78, 0.30, 0.72), Vector3(0, 0.15, -0.04), shell)
	_box(parent, Vector3(0.62, 0.20, 0.58), Vector3(0, 0.38, -0.02), shell.lightened(0.06))
	_box(parent, Vector3(0.38, 0.10, 0.34), Vector3(0.04, 0.50, -0.02), moss)
	_box(parent, Vector3(0.30, 0.28, 0.18), Vector3(0, 0.14, 0.30), dark)


static func _pleco_cave(parent: Node3D) -> void:
	var clay := Color8(136, 98, 72)
	var dark := Color8(26, 20, 18)
	_box(parent, Vector3(0.12, 0.36, 1.08), Vector3(-0.24, 0.18, 0), clay)
	_box(parent, Vector3(0.12, 0.36, 1.08), Vector3(0.24, 0.18, 0), clay)
	_box(parent, Vector3(0.58, 0.12, 1.08), Vector3(0, 0.38, 0), clay.lightened(0.08))
	_box(parent, Vector3(0.46, 0.34, 0.10), Vector3(0, 0.18, -0.50), clay.darkened(0.14))
	_box(parent, Vector3(0.36, 0.28, 0.60), Vector3(0, 0.15, 0.12), dark)


static func _shrimp_tubes(parent: Node3D) -> void:
	var ceramic := Color8(82, 74, 70)
	var hole := Color8(18, 18, 22)
	for pos in [Vector3(-0.16, 0.11, 0), Vector3(0.16, 0.11, 0), Vector3(0.0, 0.30, 0)]:
		_box(parent, Vector3(0.24, 0.20, 0.58), pos, ceramic)
		_box(parent, Vector3(0.13, 0.11, 0.60), pos, hole)


static func _hollow_log(parent: Node3D) -> void:
	var bark := Color8(88, 56, 34)
	var moss := Color8(66, 118, 56)
	var dark := Color8(24, 18, 14)
	_box(parent, Vector3(1.75, 0.36, 0.16), Vector3(0, 0.18, -0.26), bark)
	_box(parent, Vector3(1.75, 0.36, 0.16), Vector3(0, 0.18, 0.26), bark.darkened(0.06))
	_box(parent, Vector3(1.68, 0.18, 0.64), Vector3(0, 0.44, 0), bark.lightened(0.08))
	_box(parent, Vector3(1.40, 0.28, 0.38), Vector3(0, 0.16, 0), dark)
	_box(parent, Vector3(0.62, 0.10, 0.34), Vector3(-0.28, 0.56, 0.04), moss)
	_box(parent, Vector3(0.42, 0.08, 0.26), Vector3(0.42, 0.55, -0.05), moss.lightened(0.08))


static func _cholla_wood(parent: Node3D) -> void:
	var wood := Color8(186, 164, 128)
	var pore := Color8(62, 48, 34)
	_box(parent, Vector3(1.18, 0.26, 0.26), Vector3(0, 0.15, 0), wood)
	for px in [-0.40, -0.14, 0.12, 0.38]:
		_box(parent, Vector3(0.09, 0.08, 0.28), Vector3(px, 0.18, 0), pore)
		_box(parent, Vector3(0.08, 0.28, 0.08), Vector3(px + 0.06, 0.15, 0), pore)


static func _slate_cave(parent: Node3D) -> void:
	var slate := Color8(72, 76, 86)
	var dark := Color8(22, 26, 32)
	_box(parent, Vector3(0.32, 0.52, 0.68), Vector3(-0.56, 0.26, -0.06), slate.darkened(0.10))
	_box(parent, Vector3(0.32, 0.52, 0.68), Vector3(0.56, 0.26, 0.04), slate.darkened(0.08))
	_box(parent, Vector3(1.60, 0.16, 0.96), Vector3(0, 0.58, 0), slate.lightened(0.06))
	_box(parent, Vector3(0.86, 0.36, 0.54), Vector3(0, 0.18, -0.08), dark)


static func _dragon_spire(parent: Node3D) -> void:
	var ohko := Color8(146, 118, 82)
	var crevice := Color8(84, 64, 42)
	_box(parent, Vector3(0.86, 0.52, 0.76), Vector3(0, 0.26, 0), ohko.darkened(0.08))
	_box(parent, Vector3(0.62, 0.54, 0.56), Vector3(0.08, 0.74, -0.02), ohko)
	_box(parent, Vector3(0.38, 0.48, 0.36), Vector3(0.18, 1.20, 0.02), ohko.lightened(0.08))
	_box(parent, Vector3(0.20, 0.30, 0.20), Vector3(0.24, 1.54, 0.04), ohko.lightened(0.14))
	_box(parent, Vector3(0.48, 0.09, 0.60), Vector3(0.04, 0.62, 0), crevice)
	_box(parent, Vector3(0.30, 0.08, 0.40), Vector3(0.14, 1.08, 0), crevice)


static func _leaf_pile(parent: Node3D) -> void:
	var l1 := Color8(138, 82, 40)
	var l2 := Color8(116, 66, 32)
	var l3 := Color8(162, 102, 52)
	_box(parent, Vector3(0.58, 0.04, 0.38), Vector3(-0.18, 0.03, -0.10), l1)
	_box(parent, Vector3(0.52, 0.04, 0.36), Vector3(0.24, 0.05, 0.12), l2)
	_box(parent, Vector3(0.48, 0.04, 0.34), Vector3(0.04, 0.08, -0.18), l3)
	_box(parent, Vector3(0.44, 0.04, 0.32), Vector3(-0.22, 0.06, 0.22), l3.darkened(0.10))


static func _stone_lantern(parent: Node3D) -> void:
	var stone := Color8(138, 136, 130)
	var moss := Color8(72, 118, 60)
	var glow := Color8(255, 214, 128)
	_box(parent, Vector3(0.58, 0.18, 0.58), Vector3(0, 0.09, 0), stone.darkened(0.10))
	_box(parent, Vector3(0.24, 0.48, 0.24), Vector3(0, 0.42, 0), stone)
	_box(parent, Vector3(0.44, 0.10, 0.44), Vector3(0, 0.70, 0), stone.lightened(0.04))
	# Recess the light inside four corner piers. Leave a window on every side.
	_glow_box(parent, Vector3(0.23, 0.27, 0.23), Vector3(0, 0.885, 0), glow, 0.95).name = "Light"
	for x in [-0.155, 0.155]:
		for z in [-0.155, 0.155]:
			_box(parent, Vector3(0.075, 0.28, 0.075), Vector3(x, 0.88, z), stone.darkened(0.12))
	# Shadow course, overhanging eaves, stepped cap and finial.
	_box(parent, Vector3(0.46, 0.06, 0.46), Vector3(0, 1.04, 0), stone.darkened(0.20))
	_box(parent, Vector3(0.72, 0.08, 0.72), Vector3(0, 1.11, 0), stone.lightened(0.08)).name = "Eaves"
	_box(parent, Vector3(0.50, 0.08, 0.50), Vector3(0, 1.19, 0), stone)
	_box(parent, Vector3(0.28, 0.09, 0.28), Vector3(0, 1.275, 0), stone.lightened(0.06))
	_box(parent, Vector3(0.12, 0.12, 0.12), Vector3(0, 1.38, 0), stone.darkened(0.08))
	_box(parent, Vector3(0.18, 0.04, 0.11), Vector3(0.18, 1.16, 0.27), moss)
	_box(parent, Vector3(0.11, 0.06, 0.09), Vector3(0.25, 1.13, 0.33), moss.darkened(0.15))


static func _buddha_statue(parent: Node3D) -> void:
	var sand := Color8(168, 158, 138)
	var sun := sand.lightened(0.14)
	var fold := sand.darkened(0.20)
	var moss := Color8(74, 122, 66)
	# Layered plinth and folded legs. The figure faces +Z.
	_box(parent, Vector3(0.84, 0.13, 0.70), Vector3(0, 0.065, 0), fold)
	_box(parent, Vector3(0.74, 0.09, 0.62), Vector3(0, 0.175, 0), sand)
	_box(parent, Vector3(0.58, 0.21, 0.41), Vector3(0, 0.32, -0.05), fold)
	_box(parent, Vector3(0.39, 0.40, 0.32), Vector3(0, 0.61, -0.045), sand)
	for side in [-1.0, 1.0]:
		var knee := _box(parent, Vector3(0.37, 0.17, 0.24), Vector3(side * 0.18, 0.31, 0.16), sand)
		knee.rotation_degrees.y = side * 18.0
		var arm := _box(parent, Vector3(0.13, 0.30, 0.20), Vector3(side * 0.22, 0.64, 0), sand)
		arm.rotation_degrees.z = side * 12.0
		var sleeve := _box(parent, Vector3(0.23, 0.105, 0.15), Vector3(side * 0.17, 0.49, 0.14), fold)
		sleeve.rotation_degrees.y = side * 36.0
		_box(parent, Vector3(0.055, 0.14, 0.09), Vector3(side * 0.14, 0.925, -0.01), sand)
		_box(parent, Vector3(0.076, 0.023, 0.026), Vector3(side * 0.067, 0.971, 0.13), fold)
	_box(parent, Vector3(0.21, 0.072, 0.14), Vector3(0, 0.484, 0.22), sun).name = "Hands"
	var sash := _box(parent, Vector3(0.115, 0.40, 0.055), Vector3(0, 0.674, 0.115), sun)
	sash.rotation_degrees.z = 46.0
	_box(parent, Vector3(0.17, 0.10, 0.17), Vector3(0, 0.83, -0.025), fold)
	_box(parent, Vector3(0.26, 0.235, 0.26), Vector3(0, 0.955, 0), sun)
	_box(parent, Vector3(0.042, 0.073, 0.04), Vector3(0, 0.947, 0.139), sand)
	_box(parent, Vector3(0.29, 0.105, 0.29), Vector3(0, 1.095, -0.009), fold)
	_box(parent, Vector3(0.14, 0.09, 0.14), Vector3(0, 1.19, -0.02), sand)
	_box(parent, Vector3(0.15, 0.055, 0.17), Vector3(-0.20, 0.797, -0.04), moss)
	_box(parent, Vector3(0.14, 0.05, 0.09), Vector3(0.27, 0.134, 0.325), moss.darkened(0.12))


static func _coral_arch(parent: Node3D) -> void:
	var reef := Color8(178, 166, 148)
	var pink := Color8(226, 112, 146)
	var teal := Color8(74, 196, 188)
	var gold := Color8(238, 184, 78)
	_box(parent, Vector3(0.38, 0.96, 0.48), Vector3(-0.68, 0.48, 0), reef)
	_box(parent, Vector3(0.38, 0.96, 0.48), Vector3(0.68, 0.48, 0), reef.darkened(0.04))
	_box(parent, Vector3(1.66, 0.26, 0.48), Vector3(0, 0.96, 0), reef.lightened(0.05))
	_glow_box(parent, Vector3(0.36, 0.24, 0.32), Vector3(-0.42, 1.18, 0.04), pink, 0.45)
	_glow_box(parent, Vector3(0.32, 0.22, 0.30), Vector3(0.38, 1.16, -0.04), teal, 0.50)
	_glow_box(parent, Vector3(0.24, 0.18, 0.24), Vector3(0.0, 1.14, 0.06), gold, 0.40)


static func _spiderwood(parent: Node3D) -> void:
	var pale := Color8(186, 148, 102)
	var knot := Color8(138, 98, 60)
	_box(parent, Vector3(0.54, 0.28, 0.42), Vector3(0, 0.14, 0), knot)
	var b1 := _box(parent, Vector3(0.14, 1.15, 0.14), Vector3(-0.34, 0.62, 0.06), pale)
	b1.rotation_degrees = Vector3(10, 0, 28)
	var b2 := _box(parent, Vector3(0.12, 1.28, 0.12), Vector3(0.38, 0.68, -0.08), pale.lightened(0.06))
	b2.rotation_degrees = Vector3(-12, 0, -32)
	var b3 := _box(parent, Vector3(0.10, 0.92, 0.10), Vector3(0.06, 0.56, 0.28), pale.darkened(0.05))
	b3.rotation_degrees = Vector3(30, 0, -8)
	var b4 := _box(parent, Vector3(0.08, 0.72, 0.08), Vector3(-0.56, 0.98, 0.16), pale.lightened(0.08))
	b4.rotation_degrees = Vector3(14, 0, 48)


static func _seiryu_stone(parent: Node3D) -> void:
	var grey := Color8(96, 106, 118)
	var vein := Color8(196, 204, 212)
	var main_r := _box(parent, Vector3(0.72, 1.12, 0.58), Vector3(-0.08, 0.54, 0), grey)
	main_r.rotation_degrees = Vector3(4, 14, -12)
	var side_r := _box(parent, Vector3(0.46, 0.66, 0.42), Vector3(0.38, 0.32, 0.12), grey.darkened(0.08))
	side_r.rotation_degrees = Vector3(-6, -18, 16)
	var v1 := _box(parent, Vector3(0.06, 0.92, 0.60), Vector3(-0.04, 0.56, 0.02), vein)
	v1.rotation_degrees = Vector3(4, 14, -12)
	var v2 := _box(parent, Vector3(0.05, 0.50, 0.44), Vector3(0.36, 0.34, 0.12), vein)
	v2.rotation_degrees = Vector3(-6, -18, 16)


static func _mopani_stump(parent: Node3D) -> void:
	var dark := Color8(76, 48, 30)
	var ochre := Color8(168, 122, 74)
	_box(parent, Vector3(1.18, 0.36, 0.72), Vector3(0, 0.18, 0), dark)
	_box(parent, Vector3(0.84, 0.32, 0.56), Vector3(0.14, 0.44, -0.04), ochre)
	_box(parent, Vector3(0.48, 0.24, 0.36), Vector3(-0.34, 0.38, 0.10), dark.lightened(0.08))


static func _moss_ball(parent: Node3D) -> void:
	var moss := Color8(56, 118, 52)
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.40
	sm.radial_segments = 10
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.position = Vector3(0, 0.20, 0)
	mi.material_override = _mat(moss)
	parent.add_child(mi)


static func _sponge_filter(parent: Node3D) -> void:
	var foam := Color8(36, 40, 46)
	var base := Color8(26, 28, 32)
	var tube := Color8(180, 206, 220, 170)
	_box(parent, Vector3(0.46, 0.08, 0.46), Vector3(0, 0.04, 0), base)
	for i in 4:
		_box(parent, Vector3(0.40, 0.11, 0.40), Vector3(0, 0.15 + float(i) * 0.13, 0),
			foam.lightened(0.04 if i % 2 == 0 else 0.0))
	_glass(parent, Vector3(0.12, 0.56, 0.12), Vector3(0, 0.86, 0), tube)


static func _betta_hammock(parent: Node3D) -> void:
	var stem := Color8(62, 118, 56)
	var leaf := Color8(78, 152, 68)
	_box(parent, Vector3(0.10, 0.92, 0.10), Vector3(-0.18, 0.46, 0), stem)
	var pad := _box(parent, Vector3(0.56, 0.07, 0.38), Vector3(0.08, 0.94, 0), leaf)
	pad.rotation_degrees = Vector3(0, 0, 8)
	var tip := _box(parent, Vector3(0.24, 0.06, 0.24), Vector3(0.36, 0.98, 0), leaf.lightened(0.08))
	tip.rotation_degrees = Vector3(0, 0, 14)


static func _feeding_dish(parent: Node3D) -> void:
	var glass := Color8(196, 224, 232, 140)
	var pellet := Color8(136, 94, 52)
	_glass(parent, Vector3(0.68, 0.04, 0.68), Vector3(0, 0.02, 0), glass)
	_glass(parent, Vector3(0.72, 0.11, 0.05), Vector3(0, 0.07, -0.34), glass)
	_glass(parent, Vector3(0.72, 0.11, 0.05), Vector3(0, 0.07, 0.34), glass)
	_glass(parent, Vector3(0.05, 0.11, 0.64), Vector3(-0.34, 0.07, 0), glass)
	_glass(parent, Vector3(0.05, 0.11, 0.64), Vector3(0.34, 0.07, 0), glass)
	_box(parent, Vector3(0.09, 0.05, 0.09), Vector3(-0.08, 0.06, 0.04), pellet)
	_box(parent, Vector3(0.08, 0.05, 0.08), Vector3(0.10, 0.06, -0.06), pellet.darkened(0.10))


static func _catappa_bark(parent: Node3D) -> void:
	var bark := Color8(116, 68, 38)
	var inner := Color8(78, 42, 20)
	_box(parent, Vector3(1.06, 0.07, 0.44), Vector3(0, 0.04, 0), inner)
	_box(parent, Vector3(1.06, 0.28, 0.08), Vector3(0, 0.19, -0.20), bark)
	_box(parent, Vector3(1.06, 0.28, 0.08), Vector3(0, 0.19, 0.20), bark.darkened(0.05))
	_box(parent, Vector3(1.02, 0.09, 0.42), Vector3(0, 0.35, 0), bark.lightened(0.06))


static func _bonsai_tree(parent: Node3D) -> void:
	var trunk := Color8(116, 74, 42)
	var moss := Color8(62, 134, 58)
	_box(parent, Vector3(0.62, 0.18, 0.48), Vector3(0, 0.09, 0), trunk.darkened(0.10))
	var t1 := _box(parent, Vector3(0.24, 0.88, 0.22), Vector3(0.06, 0.52, 0), trunk)
	t1.rotation_degrees = Vector3(0, 0, -14)
	_box(parent, Vector3(0.92, 0.24, 0.68), Vector3(0.24, 1.06, 0.04), moss)
	_box(parent, Vector3(0.68, 0.20, 0.52), Vector3(-0.34, 0.88, -0.06), moss.darkened(0.06))
	_box(parent, Vector3(0.56, 0.18, 0.44), Vector3(0.28, 1.24, 0.02), moss.lightened(0.08))
	_box(parent, Vector3(0.32, 0.10, 0.28), Vector3(0.36, 1.35, -0.04), moss.lightened(0.18))
	_box(parent, Vector3(0.28, 0.10, 0.24), Vector3(-0.36, 1.00, 0.04), moss.lightened(0.14))


static func _shell_bed(parent: Node3D) -> void:
	var cream := Color8(224, 210, 180)
	var swirl := Color8(168, 146, 114)
	for off in [Vector3(-0.32, 0.12, -0.14), Vector3(0.28, 0.12, 0.18), Vector3(-0.08, 0.13, 0.28), Vector3(0.22, 0.11, -0.26)]:
		_box(parent, Vector3(0.28, 0.22, 0.24), off, cream)
		_box(parent, Vector3(0.16, 0.12, 0.16), off + Vector3(0.05, 0.10, 0.0), swirl)


static func _glass_lily_pipe(parent: Node3D) -> void:
	var glass := Color8(198, 232, 242, 150)
	_glass(parent, Vector3(0.14, 0.96, 0.14), Vector3(-0.10, 0.48, 0), glass)
	_glass(parent, Vector3(0.32, 0.16, 0.18), Vector3(0.08, 0.96, 0), glass)
	_glass(parent, Vector3(0.22, 0.28, 0.28), Vector3(0.24, 1.00, 0), glass)


static func _heater_tube(parent: Node3D) -> void:
	var glass := Color8(168, 194, 206, 155)
	var cap := Color8(32, 36, 42)
	var coil := Color8(248, 114, 46)
	_box(parent, Vector3(0.20, 0.14, 0.20), Vector3(0, 0.07, 0), cap)
	_glass(parent, Vector3(0.16, 1.02, 0.16), Vector3(0, 0.64, 0), glass)
	_glow_box(parent, Vector3(0.08, 0.36, 0.08), Vector3(0, 0.48, 0), coil, 1.1)
	_box(parent, Vector3(0.22, 0.16, 0.22), Vector3(0, 1.22, 0), cap)


static func _sand_castle(parent: Node3D) -> void:
	var sand := Color8(194, 152, 98)
	var cobble := Color8(168, 126, 76)
	var dark := Color8(56, 40, 26)
	# Cobbled hill base.
	_box(parent, Vector3(1.06, 0.26, 0.96), Vector3(0, 0.13, 0), cobble)
	_box(parent, Vector3(0.94, 0.18, 0.86), Vector3(0, 0.34, 0), cobble.lightened(0.06))
	for off in [Vector3(-0.42, 0.22, 0.34), Vector3(0.40, 0.20, 0.36), Vector3(-0.38, 0.24, -0.34), Vector3(0.42, 0.22, -0.32), Vector3(0.0, 0.20, 0.44)]:
		_box(parent, Vector3(0.22, 0.18, 0.20), off, cobble.darkened(0.06))
	# Central keep + doorway + slit windows.
	_box(parent, Vector3(0.56, 0.46, 0.46), Vector3(0, 0.64, 0), sand)
	_box(parent, Vector3(0.60, 0.14, 0.50), Vector3(0, 0.92, 0), sand.lightened(0.05))
	_box(parent, Vector3(0.14, 0.22, 0.06), Vector3(0, 0.52, 0.23), dark)
	for wx in [-0.16, 0.16]:
		_box(parent, Vector3(0.06, 0.12, 0.05), Vector3(wx, 0.72, 0.23), dark)
	# Left turret + conical spire.
	_box(parent, Vector3(0.26, 0.58, 0.26), Vector3(-0.34, 0.70, -0.02), sand.darkened(0.04))
	_box(parent, Vector3(0.32, 0.12, 0.32), Vector3(-0.34, 1.04, -0.02), sand.lightened(0.06))
	_box(parent, Vector3(0.22, 0.18, 0.22), Vector3(-0.34, 1.18, -0.02), sand.lightened(0.08))
	_box(parent, Vector3(0.10, 0.16, 0.10), Vector3(-0.34, 1.34, -0.02), sand.lightened(0.10))
	# Taller right turret + conical spire.
	_box(parent, Vector3(0.30, 0.68, 0.30), Vector3(0.32, 0.75, 0.04), sand)
	_box(parent, Vector3(0.06, 0.14, 0.06), Vector3(0.32, 0.82, 0.19), dark)
	_box(parent, Vector3(0.38, 0.12, 0.38), Vector3(0.32, 1.14, 0.04), sand.lightened(0.06))
	_box(parent, Vector3(0.26, 0.20, 0.26), Vector3(0.32, 1.29, 0.04), sand.lightened(0.08))
	_box(parent, Vector3(0.12, 0.20, 0.12), Vector3(0.32, 1.46, 0.04), sand.lightened(0.12))


static func _emerald_horse(parent: Node3D) -> void:
	var emerald := Color8(18, 98, 72)
	var sheen := Color8(36, 134, 98)
	var obsidian := Color8(18, 22, 24)
	# Sleek glazed plinth base.
	_box(parent, Vector3(0.42, 0.12, 0.96), Vector3(0, 0.06, 0), obsidian)
	_box(parent, Vector3(0.38, 0.035, 0.92), Vector3(0, 0.135, 0), sheen)
	# Separate weight-bearing hocks. Stagger the raised knees in profile.
	for side in [-1.0, 1.0]:
		var x: float = side * 0.108
		var lift: float = side * 0.055
		_box(parent, Vector3(0.11, 0.09, 0.15), Vector3(x, 0.19, -0.18), obsidian)
		var shin := _box(parent, Vector3(0.09, 0.25, 0.10), Vector3(x, 0.30, -0.21), emerald)
		shin.rotation_degrees.x = -18.0
		var thigh := _box(parent, Vector3(0.14, 0.31, 0.18), Vector3(x, 0.49, -0.17), sheen)
		thigh.rotation_degrees.x = 30.0
		var upper := _box(parent, Vector3(0.096, 0.32, 0.11), Vector3(x, 1.00 + lift, 0.255), emerald)
		upper.rotation_degrees.x = 68.0
		var lower := _box(parent, Vector3(0.08, 0.26, 0.08), Vector3(x, 0.955 + lift, 0.37), sheen)
		lower.rotation_degrees.x = 18.0
		_box(parent, Vector3(0.10, 0.09, 0.11), Vector3(x, 0.825 + lift, 0.335), obsidian)
		var ear := _box(parent, Vector3(0.045, 0.12, 0.07), Vector3(x * 0.65, 1.58, 0.107), emerald)
		ear.rotation_degrees.z = -side * 12.0
		_box(parent, Vector3(0.026, 0.035, 0.038), Vector3(x * 0.9, 1.49, 0.206), obsidian)
	_box(parent, Vector3(0.32, 0.42, 0.38), Vector3(0, 0.64, -0.10), emerald)
	var torso := _box(parent, Vector3(0.30, 0.56, 0.34), Vector3(0, 0.96, 0.04), sheen)
	torso.rotation_degrees.x = 22.0
	var neck := _box(parent, Vector3(0.20, 0.42, 0.24), Vector3(0, 1.28, 0.08), emerald)
	neck.rotation_degrees.x = -12.0
	for i in 3:
		var tuft := _box(parent, Vector3(0.105, 0.19, 0.12),
			Vector3(0, 1.19 + i * 0.12, -0.068 - i * 0.014), obsidian)
		tuft.rotation_degrees.x = 26.0
	var head := _box(parent, Vector3(0.19, 0.18, 0.26), Vector3(0, 1.475, 0.145), sheen)
	head.rotation_degrees.x = 16.0
	var muzzle := _box(parent, Vector3(0.15, 0.125, 0.18), Vector3(0, 1.397, 0.31), emerald)
	muzzle.rotation_degrees.x = 28.0
	var tail := _box(parent, Vector3(0.14, 0.42, 0.14), Vector3(0, 0.42, -0.34), obsidian)
	tail.rotation_degrees.x = 18.0


static func _rocket_lava_lamp(parent: Node3D) -> void:
	var silver := Color8(182, 188, 196)
	var fin_col := Color8(142, 148, 158)
	var amber_glass := Color8(226, 118, 28, 185)
	var lava_glow := Color8(255, 146, 36)
	# Three retro rocket tripod fins.
	for i in 3:
		var ang: float = float(i) * TAU / 3.0
		var fx: float = cos(ang) * 0.26
		var fz: float = sin(ang) * 0.26
		var fin := _box(parent, Vector3(0.06, 0.56, 0.22), Vector3(fx, 0.28, fz), fin_col)
		fin.rotation = Vector3(0, -ang + PI * 0.5, 0)
	# Lower silver rocket body.
	_box(parent, Vector3(0.34, 0.36, 0.34), Vector3(0, 0.46, 0), silver)
	_box(parent, Vector3(0.42, 0.12, 0.42), Vector3(0, 0.68, 0), silver.lightened(0.06))
	# Tapered amber lava glass vessel + glowing inner lava blobs.
	_glass(parent, Vector3(0.38, 0.40, 0.38), Vector3(0, 0.94, 0), amber_glass)
	_glass(parent, Vector3(0.30, 0.34, 0.30), Vector3(0, 1.28, 0), amber_glass)
	_glow_box(parent, Vector3(0.24, 0.22, 0.24), Vector3(0, 0.86, 0), lava_glow, 1.35)
	_glow_box(parent, Vector3(0.16, 0.18, 0.16), Vector3(0.03, 1.16, -0.02), lava_glow.lightened(0.15), 1.45)
	_glow_box(parent, Vector3(0.12, 0.14, 0.12), Vector3(-0.02, 1.38, 0.02), lava_glow.lightened(0.20), 1.35)
	# Silver conical nosecone.
	_box(parent, Vector3(0.28, 0.18, 0.28), Vector3(0, 1.54, 0), silver)
	_box(parent, Vector3(0.18, 0.16, 0.18), Vector3(0, 1.70, 0), silver.lightened(0.06))
	_box(parent, Vector3(0.09, 0.12, 0.09), Vector3(0, 1.82, 0), silver.lightened(0.12))


# A squared carving between two endpoints, with a slight overlap at joints.
static func _carved_stroke(parent: Node3D, a: Vector3, b: Vector3, width: float, tint: Color) -> void:
	var stroke := _box(parent, Vector3(width, a.distance_to(b) + 0.012, width), (a + b) * 0.5, tint)
	stroke.quaternion = Quaternion(Vector3.UP, a.direction_to(b))


static func _bronze_snail(parent: Node3D) -> void:
	var bronze := Color8(161, 92, 46)
	var gold := Color8(249, 188, 88)
	var patina := Color8(47, 134, 119)
	_box(parent, Vector3(1.18, 0.12, 0.54), Vector3(0, 0.06, 0), Color8(51, 57, 66))
	_box(parent, Vector3(1.09, 0.09, 0.41), Vector3(0, 0.165, 0), patina.darkened(0.35))
	_box(parent, Vector3(0.94, 0.15, 0.34), Vector3(0.04, 0.26, 0), patina)
	_box(parent, Vector3(0.21, 0.31, 0.28), Vector3(0.41, 0.38, 0), patina).rotation.z = -0.28
	_box(parent, Vector3(0.23, 0.15, 0.31), Vector3(0.49, 0.52, 0), patina.lightened(0.13))
	var hub := Vector3(-0.115, 0.61, 0)
	_box(parent, Vector3(0.71, 0.43, 0.42), hub, bronze.darkened(0.18))
	_box(parent, Vector3(0.47, 0.69, 0.43), hub, bronze)
	_box(parent, Vector3(0.59, 0.57, 0.46), hub, bronze.lightened(0.08))
	for side: float in [-1.0, 1.0]:
		var tip := Vector3(0.57, 0.76, side * 0.18)
		_carved_stroke(parent, Vector3(0.49, 0.56, side * 0.09), tip, 0.039, patina)
		_box(parent, Vector3.ONE * 0.079, tip, gold)
		var prev := hub + Vector3(0, 0, side * 0.235)
		for i in range(1, 13):
			var angle := i * PI / 4.0
			var point := hub + Vector3(cos(angle), sin(angle), 0) * (0.04 + i * 0.021)
			point.z = side * 0.235
			_carved_stroke(parent, prev, point, 0.045, gold)
			prev = point


static func _porcelain_crane(parent: Node3D) -> void:
	var ink := Color8(36, 43, 57)
	var ivory := Color8(244, 234, 208)
	var ochre := Color8(222, 155, 64)
	_box(parent, Vector3(0.79, 0.12, 0.48), Vector3(-0.06, 0.06, 0), ink)
	_box(parent, Vector3(0.67, 0.05, 0.40), Vector3(-0.06, 0.145, 0), ochre)
	for side: float in [-1.0, 1.0]:
		var ankle := Vector3(0.10 * side, 0.17, 0.074 * side)
		_carved_stroke(parent, ankle, Vector3(-0.035, 0.76, ankle.z), 0.049, ink)
		_box(parent, Vector3(0.17, 0.045, 0.07), ankle + Vector3.RIGHT * 0.04, ink)
		_box(parent, Vector3(0.43, 0.19, 0.08), Vector3(-0.12, 0.86, side * 0.16), ivory.darkened(0.12)).rotation.z = 0.21
		_box(parent, Vector3(0.26, 0.115, 0.07), Vector3(-0.335, 0.78, side * 0.15), ink).rotation.z = 0.35
	_box(parent, Vector3(0.55, 0.31, 0.31), Vector3(-0.04, 0.85, 0), ivory).rotation.z = 0.11
	_box(parent, Vector3(0.31, 0.15, 0.24), Vector3(-0.35, 0.80, 0), ink).rotation.z = 0.27
	_carved_stroke(parent, Vector3(0.14, 0.88, 0), Vector3(0.24, 1.13, 0), 0.15, ivory)
	_carved_stroke(parent, Vector3(0.24, 1.13, 0), Vector3(0.115, 1.37, 0), 0.125, ink)
	_carved_stroke(parent, Vector3(0.115, 1.37, 0), Vector3(0.20, 1.53, 0), 0.12, ivory)
	_box(parent, Vector3(0.225, 0.155, 0.17), Vector3(0.24, 1.535, 0), ivory)
	_box(parent, Vector3(0.145, 0.045, 0.15), Vector3(0.215, 1.63, 0), Color8(203, 48, 38))
	_box(parent, Vector3(0.04, 0.04, 0.182), Vector3(0.28, 1.55, 0), ink)
	_box(parent, Vector3(0.27, 0.054, 0.07), Vector3(0.48, 1.495, 0), ochre).rotation.z = -0.15


static func _lotus_lamp(parent: Node3D) -> void:
	var jade := Color8(45, 116, 107)
	_box(parent, Vector3(0.55, 0.11, 0.55), Vector3(0, 0.055, 0), jade.darkened(0.32))
	_box(parent, Vector3(0.41, 0.13, 0.41), Vector3(0, 0.17, 0), jade)
	_glow_box(parent, Vector3(0.24, 0.34, 0.24), Vector3(0, 0.39, 0), Color8(255, 199, 82), 1.2).name = "Heart"
	# Stagger the two whorls so light shows through the gaps between petals.
	for ring in 2:
		var tint := Color8(209, 86, 124) if ring == 0 else Color8(255, 172, 177)
		var tilt := 0.44 if ring == 0 else 1.06
		for i in 8:
			var yaw := Basis(Vector3.UP, (i + ring * 0.5) * TAU / 8.0)
			var axes := yaw * Basis(Vector3.RIGHT, -tilt)
			var start := yaw * Vector3(0, 0.17, 0.13)
			var petal := _box(parent, Vector3(0.20, 0.087, 0.32), start + axes.z * 0.16, tint)
			petal.basis = axes
			var tip := _box(parent, Vector3(0.115, 0.08, 0.12), start + axes.z * 0.38, tint.lightened(0.22))
			tip.basis = axes
