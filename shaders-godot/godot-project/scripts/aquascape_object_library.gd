# Pre-authored voxel objects + palette swatches for the build browser.
# AQUASCAPING_CRAFT #41–50, #75.
class_name AquascapeObjectLibrary
extends RefCounted

const CATEGORIES: Array[String] = ["Natural", "Hides", "Ornaments", "Themed", "Starter"]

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


static func is_hide_object(id: String) -> bool:
	return id in [
		"clay_pot", "coconut_hut", "pleco_cave", "shrimp_tubes",
		"hollow_log", "slate_cave", "catappa_bark", "betta_hammock",
		"cave_mouth", "arch", "coral_arch", "shipwreck", "castle", "sand_castle", "amphora",
		"bonsai_tree", "shell_bed",
	]


static func is_bubbler_object(id: String) -> bool:
	return id in ["sponge_filter", "treasure", "shipwreck", "anchor", "glass_lily_pipe"]


static func is_biofilm_object(id: String) -> bool:
	return id in [
		"cholla_wood", "leaf_pile", "catappa_bark", "moss_ball",
		"sponge_filter", "feeding_dish", "hollow_log", "mopani_stump", "bonsai_tree",
	]


static func is_tannin_object(id: String) -> bool:
	return id in ["leaf_pile", "catappa_bark", "mopani_stump", "hollow_log", "spiderwood"]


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
	return ["zen", "biotope", "shrimp_cove", "fantasy", "ruins", "reef"]


static func themed_kit_objects(kit_id: String) -> Array[String]:
	match kit_id:
		"zen":
			return ["torii", "stone_lantern", "pebble", "arch"]
		"biotope":
			return ["hollow_log", "leaf_pile", "slate_cave", "coconut_hut"]
		"shrimp_cove":
			return ["cholla_wood", "shrimp_tubes", "leaf_pile", "pebble"]
		"fantasy":
			return ["castle", "crystal_spire", "treasure"]
		"ruins":
			return ["ruin_column", "cave_mouth", "amphora"]
		"reef":
			return ["coral_arch", "shipwreck", "treasure", "anchor"]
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


static func _clay_pot_voxels() -> Array:
	var clay := Color8(182, 92, 54)
	var rim := Color8(198, 108, 66)
	var dark := Color8(48, 28, 20)
	var v: Array = []
	for z in range(-1, 2):
		v.append(_v(-1, 0, z, clay))
		v.append(_v(1, 0, z, clay))
		v.append(_v(-1, 1, z, clay.lightened(0.06)))
		v.append(_v(1, 1, z, clay.lightened(0.06)))
		v.append(_v(0, 2, z, rim))
	v.append(_v(0, 0, -1, clay.darkened(0.12)))
	v.append(_v(0, 1, -1, clay.darkened(0.10)))
	v.append(_v(0, 0, 1, dark))
	return v


static func _coconut_hut_voxels() -> Array:
	var shell := Color8(94, 58, 34)
	var moss := Color8(68, 124, 58)
	var v: Array = []
	for x in range(-1, 2):
		for z in range(-1, 2):
			if not (x == 0 and z == 1):
				v.append(_v(x, 0, z, shell))
			if absi(x) + absi(z) <= 1:
				v.append(_v(x, 1, z, shell.lightened(0.06)))
	v.append(_v(0, 2, 0, moss))
	return v


static func _pleco_cave_voxels() -> Array:
	var clay := Color8(136, 98, 72)
	var dark := Color8(36, 26, 22)
	var v: Array = []
	for z in range(-2, 2):
		v.append(_v(-1, 0, z, clay))
		v.append(_v(1, 0, z, clay))
		v.append(_v(0, 1, z, clay.lightened(0.08)))
	v.append(_v(0, 0, -2, clay.darkened(0.15)))
	v.append(_v(0, 0, 1, dark))
	return v


static func _shrimp_tubes_voxels() -> Array:
	var ceramic := Color8(82, 74, 70)
	var hole := Color8(24, 22, 24)
	return [
		_v(-1, 0, 0, ceramic), _v(-1, 0, -1, ceramic.darkened(0.08)),
		_v(1, 0, 0, ceramic), _v(1, 0, -1, ceramic.darkened(0.08)),
		_v(0, 1, 0, ceramic.lightened(0.08)), _v(0, 1, -1, ceramic),
		_v(0, 0, 0, hole),
	]


static func _hollow_log_voxels() -> Array:
	var bark := Color8(88, 56, 34)
	var inner := Color8(42, 28, 18)
	var moss := Color8(66, 118, 56)
	var v: Array = []
	for x in range(-2, 3):
		v.append(_v(x, 0, -1, bark))
		v.append(_v(x, 0, 1, bark))
		v.append(_v(x, 1, 0, bark.lightened(0.08)))
		v.append(_v(x, 0, 0, inner))
	v.append(_v(-1, 2, 0, moss))
	v.append(_v(1, 2, 0, moss.lightened(0.06)))
	return v


static func _cholla_wood_voxels() -> Array:
	var wood := Color8(186, 164, 128)
	var pore := Color8(72, 58, 42)
	var v: Array = []
	for x in range(-2, 3):
		v.append(_v(x, 0, 0, wood if x % 2 == 0 else pore))
		v.append(_v(x, 1, 0, wood.lightened(0.08) if x % 2 != 0 else wood))
	return v


static func _slate_cave_voxels() -> Array:
	var slate := Color8(72, 76, 86)
	var shadow := Color8(28, 32, 38)
	var v: Array = []
	for y in range(0, 2):
		v.append(_v(-2, y, 0, slate.darkened(0.10)))
		v.append(_v(2, y, 0, slate.darkened(0.10)))
	for x in range(-2, 3):
		for z in range(-1, 2):
			v.append(_v(x, 2, z, slate.lightened(0.06)))
	v.append(_v(0, 0, 0, shadow))
	return v


static func _dragon_spire_voxels() -> Array:
	var ohko := Color8(146, 118, 82)
	var crevice := Color8(92, 70, 46)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 2, 1, ohko, "matte", 0.0)
	v.append(_v(0, 3, 0, ohko.lightened(0.08)))
	v.append(_v(1, 3, 0, crevice))
	v.append(_v(1, 4, 0, ohko.lightened(0.12)))
	v.append(_v(1, 5, 0, ohko.lightened(0.16)))
	return v


static func _leaf_pile_voxels() -> Array:
	var leaf1 := Color8(138, 82, 40)
	var leaf2 := Color8(116, 66, 32)
	var leaf3 := Color8(162, 102, 52)
	return [
		_v(0, 0, 0, leaf1), _v(-1, 0, 0, leaf2), _v(1, 0, 0, leaf3),
		_v(0, 0, -1, leaf3), _v(0, 0, 1, leaf2), _v(1, 0, 1, leaf1),
	]


static func _stone_lantern_voxels() -> Array:
	var stone := Color8(138, 136, 130)
	var moss := Color8(72, 118, 60)
	var glow := Color8(255, 214, 128)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 0, 1, stone.darkened(0.08))
	v.append(_v(0, 1, 0, stone))
	v.append(_v(0, 2, 0, glow, "glow"))
	_append_oct_prism(v, 0, 0, 3, 3, 1, stone.lightened(0.08))
	v.append(_v(0, 4, 0, moss))
	return v


static func _buddha_statue_voxels() -> Array:
	var sand := Color8(168, 158, 138)
	var moss := Color8(74, 122, 66)
	var v: Array = []
	_append_oct_prism(v, 0, 0, 0, 0, 1, sand.darkened(0.08))
	_append_oct_prism(v, 0, 0, 1, 2, 1, sand, "matte", 0.35)
	v.append(_v(0, 3, 0, sand.lightened(0.08)))
	v.append(_v(-1, 2, 0, moss))
	return v


static func _coral_arch_voxels() -> Array:
	var reef := Color8(178, 166, 148)
	var pink := Color8(226, 112, 146)
	var teal := Color8(74, 196, 188)
	var v: Array = []
	_append_oct_prism(v, -2, 0, 0, 3, 0, reef)
	_append_oct_prism(v, 2, 0, 0, 3, 0, reef)
	for x in range(-1, 2):
		v.append(_v(x, 3, 0, reef.lightened(0.06)))
	v.append(_v(-1, 4, 0, pink))
	v.append(_v(1, 4, 0, teal))
	v.append(_v(0, 4, 0, pink.lightened(0.10)))
	return v


static func _spiderwood_voxels() -> Array:
	var pale := Color8(186, 148, 102)
	var knot := Color8(138, 98, 60)
	var v: Array = []
	for x in range(-1, 2):
		v.append(_v(x, 0, 0, knot))
	for i in range(1, 5):
		v.append(_v(-i, i, 0, pale))
		v.append(_v(i, i, (i % 2) - 1, pale.lightened(0.06)))
		v.append(_v(0, i, i >> 1, pale.darkened(0.05)))
	return v


static func _seiryu_stone_voxels() -> Array:
	var grey := Color8(96, 106, 118)
	var vein := Color8(196, 204, 212)
	var v: Array = []
	for y in 5:
		var inset: int = y >> 1
		for x in range(-2 + inset, 3 - inset):
			for z in range(-1, 2):
				var is_vein: bool = (x + y) % 3 == 0 and z == 0
				v.append(_v(x, y, z, vein if is_vein else grey.lightened(float(y) * 0.03)))
	return v


static func _mopani_stump_voxels() -> Array:
	var dark := Color8(76, 48, 30)
	var ochre := Color8(168, 122, 74)
	var v: Array = []
	for y in 3:
		for x in range(-2, 3):
			for z in range(-1, 2):
				if abs(x) == 2 and y > 1:
					continue
				v.append(_v(x, y, z, ochre if (x + y) > 0 else dark))
	return v


static func _moss_ball_voxels() -> Array:
	var moss := Color8(56, 118, 52)
	var v: Array = []
	for x in range(-1, 2):
		for y in range(0, 3):
			for z in range(-1, 2):
				if abs(x) + abs(y - 1) + abs(z) <= 2:
					v.append(_v(x, y, z, moss.lightened(float(y) * 0.06)))
	return v


static func _sponge_filter_voxels() -> Array:
	var foam := Color8(36, 40, 46)
	var tube := Color8(164, 184, 198)
	var v: Array = []
	for y in 3:
		for x in range(-1, 2):
			for z in range(-1, 2):
				if abs(x) + abs(z) <= 1:
					v.append(_v(x, y, z, foam.lightened(0.05 if y % 2 == 0 else 0.0)))
	for y in range(3, 6):
		v.append(_v(0, y, 0, tube))
	return v


static func _betta_hammock_voxels() -> Array:
	var stem := Color8(62, 118, 56)
	var leaf := Color8(78, 152, 68)
	var v: Array = []
	for y in 4:
		v.append(_v(0, y, 0, stem))
	for x in range(-1, 3):
		for z in range(-1, 2):
			v.append(_v(x, 4, z, leaf.lightened(0.06 if x > 0 else 0.0)))
	return v


static func _feeding_dish_voxels() -> Array:
	var glass := Color8(196, 224, 232)
	var pellet := Color8(136, 94, 52)
	var v: Array = []
	for x in range(-2, 3):
		for z in range(-2, 3):
			if abs(x) == 2 and abs(z) == 2:
				continue
			v.append(_v(x, 0, z, glass))
			if abs(x) == 2 or abs(z) == 2:
				v.append(_v(x, 1, z, glass.lightened(0.08)))
	v.append(_v(0, 1, 0, pellet))
	v.append(_v(1, 1, 0, pellet.darkened(0.10)))
	return v


static func _catappa_bark_voxels() -> Array:
	var bark := Color8(116, 68, 38)
	var inner := Color8(88, 48, 24)
	var v: Array = []
	for x in range(-2, 3):
		v.append(_v(x, 0, -1, bark))
		v.append(_v(x, 0, 1, bark))
		v.append(_v(x, 1, -1, bark.lightened(0.05)))
		v.append(_v(x, 1, 1, bark.lightened(0.05)))
		v.append(_v(x, 2, 0, inner))
	return v


static func _bonsai_tree_voxels() -> Array:
	var trunk := Color8(118, 76, 44)
	var moss := Color8(62, 134, 58)
	var v: Array = []
	for y in 4:
		v.append(_v(0 if y < 2 else 1, y, 0, trunk))
	for x in range(-2, 3):
		for z in range(-1, 2):
			v.append(_v(x, 4, z, moss.lightened(0.05 if x > 0 else 0.0)))
	for x in range(-1, 2):
		v.append(_v(x, 5, 0, moss.lightened(0.10)))
	return v


static func _shell_bed_voxels() -> Array:
	var cream := Color8(222, 208, 178)
	var swirl := Color8(168, 146, 114)
	var v: Array = []
	for p in [Vector3i(-2, 0, 0), Vector3i(0, 0, -1), Vector3i(2, 0, 1), Vector3i(-1, 0, 2)]:
		v.append(_v(p.x, p.y, p.z, cream))
		v.append(_v(p.x, p.y + 1, p.z, swirl))
	return v


static func _glass_lily_pipe_voxels() -> Array:
	var glass := Color8(198, 232, 242)
	var v: Array = []
	for y in 5:
		v.append(_v(0, y, 0, glass))
	v.append(_v(1, 4, 0, glass.lightened(0.08)))
	v.append(_v(2, 4, 0, glass.lightened(0.12)))
	return v


static func _heater_tube_voxels() -> Array:
	var glass := Color8(164, 186, 198)
	var cap := Color8(34, 38, 44)
	var coil := Color8(242, 108, 44)
	var v: Array = []
	v.append(_v(0, 0, 0, cap))
	for y in range(1, 5):
		v.append(_v(0, y, 0, coil if y == 2 else glass))
	v.append(_v(0, 5, 0, cap))
	return v


static func _sand_castle_voxels() -> Array:
	var sand := Color8(194, 152, 98)
	var cobble := Color8(168, 126, 76)
	var v: Array = []
	for x in range(-2, 3):
		for z in range(-1, 2):
			v.append(_v(x, 0, z, cobble))
	for x in range(-1, 2):
		for y in range(1, 3):
			v.append(_v(x, y, 0, sand))
	for y in range(1, 5):
		v.append(_v(-2, y, 0, sand))
	for y in range(1, 6):
		v.append(_v(2, y, 0, sand))
	return v


static func _bronze_snail_voxels() -> Array:
	var v: Array = []
	for x in range(-2, 3):
		v.append(_v(x, 0, 0, Color8(51, 57, 66)))
		v.append(_v(x, 1, 0, Color8(47, 134, 119)))
	for x in range(-2, 1):
		for y in range(2, 5):
			v.append(_v(x, y, 0, Color8(161, 92, 46)))
	v.append(_v(-1, 3, 1, Color8(249, 188, 88)))
	v.append(_v(2, 2, 0, Color8(47, 134, 119)))
	v.append(_v(2, 3, 0, Color8(249, 188, 88)))
	return v


static func _porcelain_crane_voxels() -> Array:
	var ink := Color8(36, 43, 57)
	var ivory := Color8(244, 234, 208)
	var v: Array = []
	for x in range(-1, 2):
		v.append(_v(x, 0, 0, ink))
		v.append(_v(x, 3, 0, ivory))
	v.append(_v(-2, 3, 0, ink))
	for y in [1, 2]:
		v.append(_v(0, y, 0, ink))
	for y in [4, 5, 6]:
		v.append(_v(1, y, 0, ink if y == 5 else ivory))
	v.append(_v(1, 7, 0, Color8(203, 48, 38)))
	v.append(_v(2, 6, 0, Color8(222, 155, 64)))
	return v


static func _lotus_lamp_voxels() -> Array:
	var v: Array = [_v(0, 0, 0, Color8(45, 116, 107))]
	for y in [1, 2]:
		v.append(_v(0, y, 0, Color8(255, 199, 82)))
	for x in range(-1, 2):
		for z in range(-1, 2):
			if x == 0 and z == 0:
				continue
			v.append(_v(x, 1, z, Color8(209, 86, 124)))
			if x == 0 or z == 0:
				v.append(_v(x * 2, 1, z * 2, Color8(255, 172, 177)))
			else:
				v.append(_v(x, 2, z, Color8(255, 172, 177)))
	return v


static func _emerald_horse_voxels() -> Array:
	var emerald := Color8(18, 98, 72)
	var obsidian := Color8(18, 22, 24)
	var v: Array = []
	for z in range(-2, 3):
		v.append(_v(0, 0, z, obsidian))
	v.append(_v(0, 1, -1, obsidian))
	v.append(_v(0, 2, -1, emerald))
	v.append(_v(0, 3, 0, emerald))
	v.append(_v(0, 4, 0, emerald))
	v.append(_v(0, 4, 1, obsidian))
	v.append(_v(0, 3, 1, obsidian))
	return v


static func _rocket_lava_lamp_voxels() -> Array:
	var silver := Color8(182, 188, 196)
	var amber := Color8(248, 138, 32)
	var v: Array = []
	v.append(_v(-1, 0, 0, silver))
	v.append(_v(1, 0, 0, silver))
	v.append(_v(0, 0, 1, silver))
	v.append(_v(0, 1, 0, silver))
	for y in range(2, 5):
		v.append(_v(0, y, 0, amber))
	v.append(_v(0, 5, 0, silver))
	v.append(_v(0, 6, 0, silver))
	return v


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
	{
		"id": "clay_pot", "name": "Terracotta Pot", "category": "Hides", "icon": "🪴",
		"description": "Sideways clay flowerpot half-buried in substrate — classic cichlid & pleco spawning cave.",
		"voxels": _clay_pot_voxels(),
	},
	{
		"id": "coconut_hut", "name": "Coconut Hut", "category": "Hides", "icon": "🥥",
		"description": "Halved coconut shell with doorway and moss cap — dwarf cichlid & betta shelter.",
		"voxels": _coconut_hut_voxels(),
	},
	{
		"id": "pleco_cave", "name": "Breeding Tube", "category": "Hides", "icon": "🧱",
		"description": "Tapered ceramic spawning tunnel — plecos, loaches, and shy catfish love it.",
		"voxels": _pleco_cave_voxels(),
	},
	{
		"id": "shrimp_tubes", "name": "Shrimp Tubes", "category": "Hides", "icon": "🪵",
		"description": "Stacked ceramic micro-tunnels — safe molting and grazing hide for shrimp colonies.",
		"voxels": _shrimp_tubes_voxels(),
	},
	{
		"id": "hollow_log", "name": "Hollow Log", "category": "Natural", "icon": "🪵",
		"description": "Gnarled sunken driftwood tunnel with moss ridge — swim-through shelter.",
		"voxels": _hollow_log_voxels(),
	},
	{
		"id": "cholla_wood", "name": "Cholla Wood", "category": "Natural", "icon": "🌵",
		"description": "Porous desert-cactus wood tube — biofilm buffet for shrimp and nano fish.",
		"voxels": _cholla_wood_voxels(),
	},
	{
		"id": "slate_cave", "name": "Slate Ledge", "category": "Natural", "icon": "🪨",
		"description": "Flat dark slate overhang on stone piers — classic cichlid spawning slab & shade.",
		"voxels": _slate_cave_voxels(),
	},
	{
		"id": "dragon_spire", "name": "Dragon Stone", "category": "Natural", "icon": "⛰",
		"description": "Angled Ohko stone pinnacle with eroded warm-ochre crevices — Iwagumi centerpiece.",
		"voxels": _dragon_spire_voxels(),
	},
	{
		"id": "leaf_pile", "name": "Almond Leaf Bed", "category": "Natural", "icon": "🍂",
		"description": "Cluster of warm Indian almond leaves — authentic blackwater litter & foraging bed.",
		"voxels": _leaf_pile_voxels(),
	},
	{
		"id": "stone_lantern", "name": "Pagoda Lantern", "category": "Themed", "icon": "🏮",
		"description": "Moss-dusted Japanese stone lantern with warm glowing chamber.",
		"voxels": _stone_lantern_voxels(),
	},
	{
		"id": "buddha_statue", "name": "Zen Meditator", "category": "Themed", "icon": "🧘",
		"description": "Weathered sandstone seated statue — serene courtyard centerpiece.",
		"voxels": _buddha_statue_voxels(),
	},
	{
		"id": "coral_arch", "name": "Reef Coral Arch", "category": "Natural", "icon": "🪸",
		"description": "Living limestone reef bridge encrusted with pink & turquoise coral heads.",
		"voxels": _coral_arch_voxels(),
	},
	{
		"id": "spiderwood", "name": "Spiderwood Root", "category": "Natural", "icon": "🌿",
		"description": "Pale branching driftwood fingers — breaks sightlines for puffers and cichlids.",
		"voxels": _spiderwood_voxels(),
	},
	{
		"id": "seiryu_stone", "name": "Seiryu Cluster", "category": "Natural", "icon": "🪨",
		"description": "Blue-grey striated limestone with white calcite veins — classic Iwagumi focal rock.",
		"voxels": _seiryu_stone_voxels(),
	},
	{
		"id": "mopani_stump", "name": "Mopani Stump", "category": "Natural", "icon": "🪵",
		"description": "Dense two-tone African driftwood stump — heavy anchor for epiphytes and grazing.",
		"voxels": _mopani_stump_voxels(),
	},
	{
		"id": "moss_ball", "name": "Marimo Moss Ball", "category": "Natural", "icon": "🟢",
		"description": "Velvety green Cladophora sphere — shrimp graze it and goldfish nudge it around.",
		"voxels": _moss_ball_voxels(),
	},
	{
		"id": "sponge_filter", "name": "Sponge Filter", "category": "Hides", "icon": "🫧",
		"description": "Breeder-safe ribbed air sponge — zero fry suction and rich biofilm grazing surface.",
		"voxels": _sponge_filter_voxels(),
	},
	{
		"id": "betta_hammock", "name": "Betta Leaf Rest", "category": "Hides", "icon": "🍃",
		"description": "Broad upturned resting leaf held up in mid-water — favorite perch for labyrinth fish.",
		"voxels": _betta_hammock_voxels(),
	},
	{
		"id": "feeding_dish", "name": "Glass Feed Dish", "category": "Hides", "icon": "🥣",
		"description": "Clear low-rimmed glass petri dish — keeps sinking wafers tidy for shrimp & corys.",
		"voxels": _feeding_dish_voxels(),
	},
	{
		"id": "catappa_bark", "name": "Catappa Bark Roll", "category": "Hides", "icon": "🪵",
		"description": "Curled Indian almond bark tube — dark cozy hide that releases gentle tannins.",
		"voxels": _catappa_bark_voxels(),
	},
	{
		"id": "bonsai_tree", "name": "Bonsai Driftwood", "category": "Natural", "icon": "🌳",
		"description": "Miniature gnarled driftwood tree topped with velvety moss canopy pads.",
		"voxels": _bonsai_tree_voxels(),
	},
	{
		"id": "shell_bed", "name": "Escargot Shell Bed", "category": "Hides", "icon": "🐚",
		"description": "Cluster of pale spiral Lake Tanganyika shells — cozy shelters for dwarf cichlids & shrimp.",
		"voxels": _shell_bed_voxels(),
	},
	{
		"id": "glass_lily_pipe", "name": "Glass Lily Pipe", "category": "Themed", "icon": "🫧",
		"description": "Blown-glass rimless filter trumpet — sleek surface ripple and gentle aeration.",
		"voxels": _glass_lily_pipe_voxels(),
	},
	{
		"id": "heater_tube", "name": "Aquarium Heater", "category": "Starter", "icon": "🌡",
		"description": "Classic glass immersion heater with warm amber thermostat indicator.",
		"voxels": _heater_tube_voxels(),
	},
	{
		"id": "sand_castle", "name": "Sandstone Fairy Castle", "category": "Ornaments", "icon": "🏰",
		"description": "Textured warm sandstone turret castle perched on a cobbled hill — fish love weaving around its spires.",
		"voxels": _sand_castle_voxels(),
	},
	{
		"id": "emerald_horse", "name": "Emerald Rearing Horse", "category": "Ornaments", "icon": "🐎",
		"description": "Glossy mid-century emerald and obsidian glazed ceramic stallion — striking vertical focal point.",
		"voxels": _emerald_horse_voxels(),
	},
	{
		"id": "bronze_snail", "name": "Bronze Snail", "category": "Ornaments", "icon": "🐌",
		"description": "A weathered copper snail with a raised gold spiral on both sides of its shell.",
		"voxels": _bronze_snail_voxels(),
	},
	{
		"id": "porcelain_crane", "name": "Porcelain Crane", "category": "Ornaments", "icon": "🪶",
		"description": "A red-crowned crane in ivory and ink glazes on a gold-edged plinth.",
		"voxels": _porcelain_crane_voxels(),
	},
	{
		"id": "lotus_lamp", "name": "Lotus Lamp", "category": "Ornaments", "icon": "🪷",
		"description": "Two tiers of rose petals cradle a glowing amber heart.",
		"voxels": _lotus_lamp_voxels(),
	},
	{
		"id": "rocket_lava_lamp", "name": "Rocket Lava Lamp", "category": "Themed", "icon": "🚀",
		"description": "Retro silver three-fin rocket with a warm glowing amber core — a surreal beacon for curious fish.",
		"voxels": _rocket_lava_lamp_voxels(),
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
