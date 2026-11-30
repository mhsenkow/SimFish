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
		_:
			_box(root, Vector3(0.6, 0.6, 0.6), Vector3(0, 0.3, 0), Color8(120, 115, 125))
	return root


static func _mat(color: Color) -> Material:
	return VoxelMat.make(color)


static func _glass(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := _box(parent, size, pos, color)
	mi.material_override = VoxelMat.make_translucent(color)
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
