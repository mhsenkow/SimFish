# Pre-authored voxel objects + palette swatches for the build browser.
# AQUASCAPING_CRAFT #41–50, #75.
class_name AquascapeObjectLibrary
extends RefCounted

const CATEGORIES: Array[String] = ["Natural", "Ornaments", "Themed", "Starter"]

const BUILD_PALETTE: Array[Color] = [
	Color8(85, 85, 96), Color8(120, 120, 130), Color8(105, 100, 92),
	Color8(78, 52, 32), Color8(58, 38, 22), Color8(120, 85, 56),
	Color8(225, 215, 185), Color8(180, 160, 120), Color8(200, 200, 210),
	Color8(220, 180, 80), Color8(180, 100, 60), Color8(100, 140, 180),
	Color8(140, 90, 70), Color8(60, 60, 70), Color8(255, 220, 140),
	Color8(100, 200, 220),
]

static func all_objects() -> Array[Dictionary]:
	_ensure_objects()
	var out: Array[Dictionary] = []
	for o in _OBJECTS:
		out.append(o.duplicate(true))
	return out


static func get_object(id: String) -> Dictionary:
	_ensure_objects()
	for o in _OBJECTS:
		if String(o.get("id", "")) == id:
			return o.duplicate(true)
	return {}


static func voxels_for(id: String, params: Dictionary = {}) -> Array:
	var v: Array = []
	if id == "castle" and (params.has("towers") or params.has("height")):
		v = _castle_voxels_parametric(params)
	else:
		var o: Dictionary = get_object(id)
		v = o.get("voxels", [])
	if v.is_empty():
		return v
	var age: float = float(params.get("tank_age_days", 0.0))
	if age > 0.0:
		var meta: Dictionary = get_object(id)
		if String(meta.get("category", "")) == "Ornaments":
			var chip_seed: int = int(params.get("rng_seed", hash(id)))
			v = apply_ornament_edge_chips(v, age, chip_seed)
	return v


const ORNAMENT_CHIP_MIN_DAYS: float = 60.0


# VISUAL_TRUTH_500 #199 — bright exposed material on worn ornament corners (tank age).
static func apply_ornament_edge_chips(cells: Array, tank_age_days: float, rng_seed: int) -> Array:
	if tank_age_days < ORNAMENT_CHIP_MIN_DAYS or cells.is_empty():
		return cells
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var wear: float = clampf((tank_age_days - ORNAMENT_CHIP_MIN_DAYS) / 120.0, 0.0, 1.0)
	var out: Array = []
	var min_o := Vector3i(999999, 999999, 999999)
	var max_o := Vector3i(-999999, -999999, -999999)
	var occupied: Dictionary = {}
	for raw in cells:
		if not (raw is Dictionary):
			continue
		out.append(raw.duplicate(true))
		if not raw.get("offset_i") is Vector3i:
			continue
		var off: Vector3i = raw.offset_i
		occupied[off] = true
		min_o.x = mini(min_o.x, off.x)
		min_o.y = mini(min_o.y, off.y)
		min_o.z = mini(min_o.z, off.z)
		max_o.x = maxi(max_o.x, off.x)
		max_o.y = maxi(max_o.y, off.y)
		max_o.z = maxi(max_o.z, off.z)
	for i in out.size():
		var d: Dictionary = out[i]
		if not d.get("offset_i") is Vector3i:
			continue
		var off: Vector3i = d.offset_i
		var on_bounds: int = 0
		if off.x == min_o.x or off.x == max_o.x:
			on_bounds += 1
		if off.y == min_o.y or off.y == max_o.y:
			on_bounds += 1
		if off.z == min_o.z or off.z == max_o.z:
			on_bounds += 1
		if on_bounds < 2:
			continue
		if rng.randf() > wear * 0.55 + 0.12:
			continue
		var base: Color = d.get("color", Color.WHITE)
		d["color"] = base.lightened(0.18 + wear * 0.14)
		var chip_dir := Vector3i(
			1 if off.x == max_o.x else (-1 if off.x == min_o.x else 0),
			1 if off.y == max_o.y else (-1 if off.y == min_o.y else 0),
			1 if off.z == max_o.z else (-1 if off.z == min_o.z else 0),
		)
		var chip_pos: Vector3i = off + chip_dir
		if chip_dir != Vector3i.ZERO and not occupied.has(chip_pos):
			out.append(_v(chip_pos.x, chip_pos.y, chip_pos.z,
				base.lightened(0.28 + wear * 0.16), String(d.get("finish", "matte"))))
			occupied[chip_pos] = true
	return out


static func list_by_category(cat: String) -> Array[Dictionary]:
	_ensure_objects()
	var out: Array[Dictionary] = []
	for o in _OBJECTS:
		if String(o.get("category", "")) == cat:
			out.append(o.duplicate(true))
	return out


static func themed_kit_ids() -> Array[String]:
	return ["zen", "fantasy", "ruins", "reef"]


static func themed_kit_objects(kit_id: String) -> Array[String]:
	match kit_id:
		"zen":
			return ["torii", "pebble", "arch"]
		"fantasy":
			return ["castle", "crystal_spire", "treasure"]
		"ruins":
			return ["ruin_column", "cave_mouth", "amphora"]
		"reef":
			return ["shipwreck", "treasure", "anchor"]
	return []


static func _v(ix: int, iy: int, iz: int, color: Color, finish: String = "matte") -> Dictionary:
	return {"offset_i": Vector3i(ix, iy, iz), "color": color, "finish": finish}


# VISUAL_TRUTH_500 #198 — inscribed octagon disk (no outer-corner boxes on towers).
static func _oct_disk(dx: int, dz: int, radius: int) -> bool:
	if radius <= 0:
		return dx == 0 and dz == 0
	if absi(dx) > radius or absi(dz) > radius:
		return false
	return not (absi(dx) == radius and absi(dz) == radius)


static func _append_oct_prism(v: Array, cx: int, cz: int, y_min: int, y_max: int,
		base_radius: int, color: Color, finish: String = "matte",
		taper_per_y: float = 0.0) -> void:
	for y in range(y_min, y_max + 1):
		var shrink: int = int(floor(float(y - y_min) * taper_per_y))
		var r: int = maxi(0, base_radius - shrink)
		for dx in range(-base_radius, base_radius + 1):
			for dz in range(-base_radius, base_radius + 1):
				if _oct_disk(dx, dz, r):
					v.append(_v(cx + dx, y, cz + dz, color, finish))


static func _append_corner_oct_tower(v: Array, anchor_x: int, anchor_z: int,
		y_min: int, y_max: int, color: Color, finish: String = "matte",
		taper_per_y: float = 0.35) -> void:
	var sx: int = -1 if anchor_x < 0 else 1
	var sz: int = -1 if anchor_z < 0 else 1
	if anchor_x == 0:
		sx = 1
	if anchor_z == 0:
		sz = 1
	_append_oct_prism(v, anchor_x + sx, anchor_z + sz, y_min, y_max, 1, color, finish, taper_per_y)


static func _append_tapered_mast(v: Array, base_x: int, base_z: int, y_min: int, y_max: int,
		color: Color, finish: String = "matte") -> void:
	var height: int = maxi(1, y_max - y_min)
	for y in range(y_min, y_max + 1):
		var t: float = float(y - y_min) / float(height)
		var r: int = 0 if t > 0.58 else 1
		if r <= 0:
			v.append(_v(base_x, y, base_z, color, finish))
		else:
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					if _oct_disk(dx, dz, r):
						v.append(_v(base_x + dx, y, base_z + dz, color, finish))


static func _castle_voxels() -> Array:
	var stone := Color8(130, 125, 135)
	var dark := Color8(75, 70, 78)
	var gold := Color8(220, 190, 90)
	var v: Array = []
	for x in range(-2, 3):
		for z in range(-2, 3):
			for y in range(0, 4):
				if absi(x) == 2 or absi(z) == 2 or y == 0:
					v.append(_v(x, y, z, stone if y > 0 else dark))
	for tx in [-2, 2]:
		for tz in [-2, 2]:
			_append_corner_oct_tower(v, tx, tz, 4, 6, stone, "matte", 0.32)
			_append_oct_prism(v, tx + (-1 if tx < 0 else 1), tz + (-1 if tz < 0 else 1),
				7, 7, 0, gold, "glow", 0.0)
	v.append(_v(0, 1, 2, Color8(40, 35, 45), "glass"))
	return v


static func _castle_voxels_parametric(params: Dictionary) -> Array:
	var towers: int = clampi(int(params.get("towers", 4)), 2, 6)
	var height: int = clampi(int(params.get("height", 7)), 4, 10)
	var stone := Color8(130, 125, 135)
	var dark := Color8(75, 70, 78)
	var gold := Color8(220, 190, 90)
	var v: Array = []
	for x in range(-2, 3):
		for z in range(-2, 3):
			for y in range(0, mini(4, height - 2)):
				if absi(x) == 2 or absi(z) == 2 or y == 0:
					v.append(_v(x, y, z, stone if y > 0 else dark))
	var tower_positions: Array = []
	if towers <= 4:
		tower_positions = [Vector3i(-2, 0, -2), Vector3i(2, 0, -2), Vector3i(-2, 0, 2), Vector3i(2, 0, 2)]
	else:
		for a in range(towers):
			var ang: float = TAU * float(a) / float(towers)
			tower_positions.append(Vector3i(int(round(cos(ang) * 2.0)), 0, int(round(sin(ang) * 2.0))))
	for tp in tower_positions:
		_append_corner_oct_tower(v, tp.x, tp.z, 4, height - 1, stone, "matte", 0.28)
		var sx: int = -1 if tp.x < 0 else 1
		var sz: int = -1 if tp.z < 0 else 1
		_append_oct_prism(v, tp.x + sx, tp.z + sz, height, height, 0, gold, "glow", 0.0)
	return v


static func _shipwreck_voxels() -> Array:
	var hull := Color8(95, 65, 35)
	var deck := Color8(120, 85, 50)
	var v: Array = []
	for x in range(-3, 4):
		v.append(_v(x, 0, 0, hull))
		v.append(_v(x, 1, 0, deck if x % 2 == 0 else hull))
	for z in range(1, 3):
		for x in range(-2, 3):
			v.append(_v(x, 0, z, hull))
	_append_tapered_mast(v, -2, 0, 0, 3, hull)
	v.append(_v(3, 1, 1, hull))
	return v


static func _arch_voxels() -> Array:
	var rock := Color8(110, 105, 115)
	var moss := Color8(62, 112, 58)
	var v: Array = []
	_append_oct_prism(v, -2, 0, 0, 4, 0, rock)
	_append_oct_prism(v, 2, 0, 0, 4, 0, rock)
	for x in range(-1, 2):
		v.append(_v(x, 4, 0, rock.lightened(0.04)))
	v.append(_v(0, 3, 0, moss))
	return v


static func _treasure_voxels() -> Array:
	var wood := Color8(100, 70, 40)
	var gold := Color8(230, 200, 80)
	return [
		_v(0, 0, 0, wood), _v(-1, 0, 0, wood), _v(1, 0, 0, wood),
		_v(0, 0, -1, wood), _v(0, 0, 1, wood),
		_v(0, 1, 0, gold, "metal"), _v(0, 2, 0, gold, "glow"),
	]


static func _torii_voxels() -> Array:
	var red := Color8(180, 50, 45)
	var dark := Color8(50, 35, 25)
	var v: Array = []
	_append_oct_prism(v, -2, 0, 0, 3, 0, red)
	_append_oct_prism(v, 2, 0, 0, 3, 0, red)
	v.append(_v(-2, 4, 0, dark))
	v.append(_v(2, 4, 0, dark))
	for x in range(-3, 4):
		v.append(_v(x, 4, 0, red))
	return v


static func _ruin_column_voxels() -> Array:
	var stone := Color8(165, 160, 150)
	var algae := Color8(58, 110, 62)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 4, 1, stone, "matte", 0.12)
	_append_oct_prism(v, 0, 0, 5, 5, 0, stone.lightened(0.1))
	v.append(_v(1, 3, 0, stone.darkened(0.15)))
	for dz in [-1, 1]:
		v.append(_v(0, 0, dz, algae))
	for dx in [-1, 1]:
		v.append(_v(dx, 0, 0, algae))
	return v


static func _pebble_voxels() -> Array:
	var c := Color8(115, 110, 105)
	return [_v(0, 0, 0, c), _v(1, 0, 0, c.darkened(0.1)), _v(0, 0, 1, c.lightened(0.05))]


static func _boulder_voxels() -> Array:
	var c := Color8(100, 95, 105)
	var v: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			for y in range(0, 2):
				if absi(x) + absi(z) + y < 3:
					v.append(_v(x, y, z, c if y == 0 else c.lightened(0.08)))
	return v


static func _cave_mouth_voxels() -> Array:
	var rock := Color8(95, 90, 100)
	var dark := Color8(45, 40, 48)
	var v: Array = []
	_append_oct_prism(v, -2, 0, 0, 3, 0, rock)
	_append_oct_prism(v, 2, 0, 0, 3, 0, rock)
	for x in range(-1, 2):
		v.append(_v(x, 4, 0, rock))
	for x in range(-1, 2):
		v.append(_v(x, 0, 0, dark, "glass"))
	return v


static func _amphora_voxels() -> Array:
	var clay := Color8(140, 100, 70)
	var band := Color8(214, 196, 168)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 0, 1, clay.darkened(0.06))
	_append_oct_prism(v, 0, 0, 1, 1, 1, clay.lightened(0.05))
	v.append(_v(0, 2, 0, band))
	_append_oct_prism(v, 0, 0, 3, 3, 0, clay.darkened(0.1))
	return v


static func _crystal_spire_voxels() -> Array:
	var base := Color8(110, 80, 160)
	var tip := Color8(180, 140, 255)
	var v: Array = []
	for y in range(0, 5):
		var r: int = maxi(0, 2 - (y >> 1))
		var col: Color = base.lightened(float(y) * 0.06)
		_append_oct_prism(v, 0, 0, y, y, r, col, "matte", 0.0)
	v.append(_v(0, 5, 0, tip, "glow"))
	v.append(_v(1, 2, 0, tip, "glass"))
	return v


static func _anchor_voxels() -> Array:
	var iron := Color8(90, 95, 105)
	var rust := Color8(120, 70, 45)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 2, 0, iron, "metal")
	_append_oct_prism(v, 0, 0, 0, 0, 1, rust, "metal")
	_append_oct_prism(v, -1, 0, 0, 0, 0, rust, "metal")
	_append_oct_prism(v, 1, 0, 0, 0, 0, rust, "metal")
	v.append(_v(0, 0, -1, iron, "metal"))
	return v


static func _seasonal_pumpkin_voxels() -> Array:
	var orange := Color8(200, 110, 40)
	var stem := Color8(80, 120, 50)
	return [
		_v(0, 0, 0, orange), _v(-1, 0, 0, orange), _v(1, 0, 0, orange),
		_v(0, 0, -1, orange), _v(0, 0, 1, orange), _v(0, 1, 0, stem),
	]


static func _seasonal_gift_voxels() -> Array:
	var gift_wrap := Color8(180, 50, 60)
	var ribbon := Color8(220, 210, 80)
	return [
		_v(0, 0, 0, gift_wrap), _v(-1, 0, 0, gift_wrap), _v(1, 0, 0, gift_wrap),
		_v(0, 1, 0, gift_wrap), _v(0, 0, 0, ribbon, "glow"),
	]


static func _seasonal_blossom_voxels() -> Array:
	var trunk := Color8(78, 52, 32)
	var bloom := Color8(240, 180, 210)
	return [
		_v(0, 0, 0, trunk), _v(0, 1, 0, trunk), _v(-1, 2, 0, bloom),
		_v(1, 2, 0, bloom), _v(0, 2, 1, bloom),
	]


static var _OBJECTS: Array[Dictionary] = []


static func _ensure_objects() -> void:
	if not _OBJECTS.is_empty():
		return
	_OBJECTS = [
	{
		"id": "castle", "name": "Stone Castle", "category": "Ornaments", "icon": "🏰",
		"description": "Towers, walls, and a golden keep — classic aquarium kitsch.",
		"voxels": _castle_voxels(),
	},
	{
		"id": "shipwreck", "name": "Shipwreck", "category": "Ornaments", "icon": "🚢",
		"description": "Broken hull with listing deck — fish love the hidey holes.",
		"voxels": _shipwreck_voxels(),
	},
	{
		"id": "treasure", "name": "Treasure Chest", "category": "Ornaments", "icon": "💎",
		"description": "Open chest with a golden glow — bubble emitter ready.",
		"bubble_emitter": true,
		"voxels": _treasure_voxels(),
	},
	{
		"id": "arch", "name": "Stone Arch", "category": "Natural", "icon": "⌒",
		"description": "Natural stone arch — swim-through centerpiece.",
		"voxels": _arch_voxels(),
	},
	{
		"id": "torii", "name": "Torii Gate", "category": "Themed", "icon": "⛩",
		"description": "Zen gate — pairs with stepping stones and lanterns.",
		"voxels": _torii_voxels(),
	},
	{
		"id": "ruin_column", "name": "Broken Column", "category": "Themed", "icon": "🏛",
		"description": "Greek ruin fragment — stack several for a temple row.",
		"voxels": _ruin_column_voxels(),
	},
	{
		"id": "pebble", "name": "Pebble Cluster", "category": "Natural", "icon": "●",
		"description": "Small stones — scatter for texture.",
		"voxels": _pebble_voxels(),
	},
	{
		"id": "boulder", "name": "Boulder", "category": "Natural", "icon": "🪨",
		"description": "Multi-voxel rounded rock — Iwagumi-friendly.",
		"voxels": _boulder_voxels(),
	},
	{
		"id": "cave_mouth", "name": "Cave Mouth", "category": "Natural", "icon": "🕳",
		"description": "Swim-through cave entrance — fish hide inside.",
		"voxels": _cave_mouth_voxels(),
	},
	{
		"id": "amphora", "name": "Amphora", "category": "Themed", "icon": "🏺",
		"description": "Clay pot tunnel — classic swim-through ornament.",
		"voxels": _amphora_voxels(),
	},
	{
		"id": "crystal_spire", "name": "Crystal Spire", "category": "Themed", "icon": "🔮",
		"description": "Fantasy crystal tower with a glowing tip.",
		"voxels": _crystal_spire_voxels(),
	},
	{
		"id": "anchor", "name": "Sunken Anchor", "category": "Themed", "icon": "⚓",
		"description": "Reef wreck accent — rusted iron anchor.",
		"voxels": _anchor_voxels(),
	},
	]
	var month: int = Time.get_datetime_dict_from_system().get("month", 1)
	if month in [10, 11]:
		_OBJECTS.append({
			"id": "pumpkin", "name": "Pumpkin", "category": "Starter", "icon": "🎃",
			"description": "Seasonal novelty — autumn delight.",
			"voxels": _seasonal_pumpkin_voxels(),
		})
	elif month == 12:
		_OBJECTS.append({
			"id": "gift_box", "name": "Gift Box", "category": "Starter", "icon": "🎁",
			"description": "Seasonal novelty — winter cheer.",
			"voxels": _seasonal_gift_voxels(),
		})
	elif month in [3, 4]:
		_OBJECTS.append({
			"id": "blossom_tree", "name": "Blossom Tree", "category": "Starter", "icon": "🌸",
			"description": "Seasonal novelty — spring accent.",
			"voxels": _seasonal_blossom_voxels(),
		})
