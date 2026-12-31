# Editable 3D terrain grid for the tank floor and aquascape sculpting.
#
# Each cell stores a Material + nutrient value. EMPTY cells are skipped during
# mesh generation (voids / caves). Soil types use distinct color ramps from
# TankConfig.SUBSTRATE_PROFILES so sand, gravel, aquasoil, and peat read
# clearly different in the viewport.

class_name TerrainVoxelGrid
extends RefCounted

enum CellMaterial {
	EMPTY = 0,
	GRAVEL = 1,
	AQUASOIL = 2,
	SAND = 3,
	ECO_SOIL = 4,
	PEAT = 5,
	LAVA_ROCK = 6,
	WHITE_SAND = 7,
	DARK_SOIL = 8,
	CLAY = 9,
	CRUSHED_CORAL = 10,
}

const CELL_SIZE: float = 0.4
const EXTRA_SCULPT_ROWS: int = 14

const PROFILE_BY_MATERIAL: Dictionary = {
	CellMaterial.GRAVEL: "inert_gravel",
	CellMaterial.AQUASOIL: "aquasoil",
	CellMaterial.SAND: "sand",
	CellMaterial.ECO_SOIL: "eco_complete",
	CellMaterial.PEAT: "eco_complete",
	CellMaterial.LAVA_ROCK: "inert_gravel",
	CellMaterial.WHITE_SAND: "sand",
	CellMaterial.DARK_SOIL: "eco_complete",
	CellMaterial.CLAY: "eco_complete",
	CellMaterial.CRUSHED_CORAL: "sand",
}

const BASELINE_BY_MATERIAL: Dictionary = {
	CellMaterial.GRAVEL: 0.05,
	CellMaterial.AQUASOIL: 0.30,
	CellMaterial.SAND: 0.10,
	CellMaterial.ECO_SOIL: 0.50,
	CellMaterial.PEAT: 0.58,
	CellMaterial.LAVA_ROCK: 0.04,
	CellMaterial.WHITE_SAND: 0.08,
	CellMaterial.DARK_SOIL: 0.42,
	CellMaterial.CLAY: 0.22,
	CellMaterial.CRUSHED_CORAL: 0.12,
}

# VISUAL_TRUTH_500 #153 — fresh substrate compacts from ~4 % loft to settled over a week.
const FRESH_BED_LOFT: float = 1.04
const FRESH_BED_SETTLE_DAYS: float = 7.0
# VISUAL_TRUTH_500 #154 — compressed planting ring fades over one tank day.
const PLANTING_MARK_FADE_DAYS: float = 1.0
const PLANTING_RING_INNER_FRAC: float = 0.52
# VISUAL_TRUTH_500 #155 — mulm/film on exposed cap cells (1 = fresh film).
const BED_FILM_REGROW_PER_DAY: float = 0.22
# VISUAL_TRUTH_500 #138 — terrace steps taller than this get a stone/wood retain.
const TERRACE_RETAIN_MIN_STEP: int = 3
# VISUAL_TRUTH_500 #140 — worn footpath half-width in cells (open sand spline).
const WORN_PATH_HALF_WIDTH_CELLS: float = 1.15
# VISUAL_TRUTH_500 #141 — one-cell grain berm along tank glass lines.
const GLASS_GRAIN_BERM_INSET: int = 0
# VISUAL_TRUTH_500 #145 — digging fish craters refill slowly over tank days.
const DIG_PIT_RELAX_PER_DAY: float = 0.22
# VISUAL_TRUTH_500 #148 — flow above this erodes sand cap toward soil below.
const FLOW_CAP_ERODE_THRESHOLD: float = 0.38
# VISUAL_TRUTH_500 #151 — dawn ridge furrows fade through the day.
const SNAIL_FURROW_DECAY_PER_DAY: float = 1.85
const SNAIL_FURROW_DAWN_START_H: float = 5.0
const SNAIL_FURROW_DAWN_END_H: float = 8.0
# VISUAL_TRUTH_500 #152 — ripple wavelength along the bed (world units).
const FLOW_SAND_RIPPLE_WAVE: float = 1.12
# VISUAL_TRUTH_500 #142 — cap/soil strata band thickness from the front pane.
const GLASS_STRATA_BAND_DEPTH: int = 2
# VISUAL_TRUTH_500 #143 — mulm chips in one corner before berm sculpting.
const MULM_BERM_MIN_CHIPS: int = 4
const MULM_BERM_LOW_FLOW_MAX: float = 0.22
# VISUAL_TRUTH_500 #149 — pebble radius power-law (many small, few large).
const PEBBLE_POWER_LAW_ALPHA: float = 2.35
const PEBBLE_SIZE_MIN: float = 0.10
const PEBBLE_SIZE_MAX: float = 0.44
const PEBBLE_NEAR_BASE_CELLS: float = 6.0
# VISUAL_TRUTH_500 #163 — soil tunnel entrance width at the glass face.
const TUNNEL_DOOR_MAX: int = 2
# VISUAL_TRUTH_500 #164 — trumpet-snail cone pile inset from the pane.
const SNAIL_CONE_GLASS_BAND: int = 3
# VISUAL_TRUTH_500 #137 — plant-free open-sand wedge depth from the front pane.
const OPEN_SAND_WEDGE_DEFAULT_FRAC: float = 0.28
# VISUAL_TRUTH_500 #147 — cap-grain tilt from a deep soil gas burp.
const BED_GAS_BURP_MIN_SOIL_DEPTH: int = 3
const BED_GAS_BURP_HALF_CELL: float = CELL_SIZE * 0.5
const BED_GAS_BURP_LINGER_DAYS: float = 0.06
# VISUAL_TRUTH_500 #156 — fert tab disc dissolve at the glass face.
const ROOT_TAB_GLASS_DISSOLVE_S: float = 210.0
const ROOT_TAB_DISC_RADIUS: float = CELL_SIZE * 0.34
# VISUAL_TRUTH_500 #167 — waste chips sink into grain gaps before mulm.
const AGED_WASTE_SINK_THRESHOLD_DAYS: float = 2.4
const AGED_WASTE_SINK_DEPTH: float = CELL_SIZE * 0.5
# VISUAL_TRUTH_500 #173 — burrow entrance ovals at driftwood bases.
const BURROW_DOOR_MAX: int = 2
# VISUAL_TRUTH_500 #172 — loose grain slips when a neighbor is >1 cell lower (~30°).
const REPOSE_MAX_STEP_CELLS: int = 1
const REPOSE_TRICKLE_PER_DAY: float = 2.8

const LEAK_BY_MATERIAL: Dictionary = {
	CellMaterial.GRAVEL: 0.0,
	CellMaterial.AQUASOIL: 0.00015,
	CellMaterial.SAND: 0.00003,
	CellMaterial.ECO_SOIL: 0.00030,
	CellMaterial.PEAT: 0.00022,
	CellMaterial.LAVA_ROCK: 0.0,
	CellMaterial.WHITE_SAND: 0.00002,
	CellMaterial.DARK_SOIL: 0.00028,
	CellMaterial.CLAY: 0.00008,
	CellMaterial.CRUSHED_CORAL: 0.00005,
}

# High-contrast display tints chosen to survive palette quantization.
# Each entry: [surface, mid, deep] — surface is what you see when sculpting.
const DISPLAY_RAMP: Dictionary = {
	CellMaterial.GRAVEL: [
		Color8(176, 154, 112), Color8(128, 132, 138), Color8(158, 92, 64),
		Color8(214, 198, 164), Color8(96, 100, 108),
	],
	CellMaterial.AQUASOIL: [
		Color8(42, 28, 20), Color8(24, 16, 12), Color8(62, 40, 26),
		Color8(86, 58, 34),
	],
	CellMaterial.SAND: [
		Color8(232, 210, 170), Color8(220, 196, 154), Color8(214, 188, 142),
		Color8(168, 142, 104),
	],
	CellMaterial.ECO_SOIL: [
		Color8(18, 14, 12), Color8(72, 28, 24), Color8(28, 16, 14),
		Color8(48, 18, 16),
	],
	CellMaterial.PEAT: [
		Color8(48, 32, 20), Color8(36, 24, 16), Color8(62, 48, 28),
		Color8(70, 62, 32),
	],
	CellMaterial.LAVA_ROCK: [
		Color8(140, 52, 32), Color8(22, 18, 18), Color8(96, 36, 24),
		Color8(16, 14, 14),
	],
	CellMaterial.WHITE_SAND: [
		Color8(236, 234, 228), Color8(196, 204, 210), Color8(220, 218, 212),
		Color8(176, 184, 192),
	],
	CellMaterial.DARK_SOIL: [
		Color8(28, 22, 18), Color8(18, 14, 12), Color8(22, 18, 16),
		Color8(168, 156, 140),
	],
	CellMaterial.CLAY: [
		Color8(176, 84, 48), Color8(168, 78, 44), Color8(184, 90, 52),
	],
	CellMaterial.CRUSHED_CORAL: [
		Color8(236, 230, 222), Color8(214, 160, 150), Color8(168, 168, 164),
		Color8(228, 196, 186),
	],
}

var half_w: float = 8.0
var half_d: float = 4.0
var y_max: float = 1.6
var y_origin: float = 0.0
var cols: int = 0
var depths: int = 0
var rows: int = 0
var base_rows: int = 0
var materials: PackedByteArray = PackedByteArray()
var nutrients: PackedFloat32Array = PackedFloat32Array()
var _sculpt_touched_columns: Dictionary = {}
var _planting_mark_strength: Dictionary = {}
var _column_bed_film: Dictionary = {}
var _glass_line_wet: Dictionary = {}
var _pending_glass_grain: bool = false
var _dig_pit_restore: Dictionary = {}
var _snail_furrow_lift: Dictionary = {}
var _snail_furrow_extra: Dictionary = {}
var _sand_ripple_mark: Dictionary = {}
var _open_sand_foreground: Dictionary = {}
var _open_sand_wedge_frac: float = -1.0
var _cap_grain_tilt: Dictionary = {}


static func material_from_substrate_type(substrate_key: String) -> int:
	match substrate_key:
		"sand", "ocean_sand", "black_diamond":
			return CellMaterial.SAND
		"inert_gravel", "flourite_red":
			return CellMaterial.GRAVEL
		"eco_complete":
			return CellMaterial.ECO_SOIL
		_:
			return CellMaterial.AQUASOIL


static func material_from_tool(tool: String) -> int:
	match tool:
		"dirt", "aquasoil":
			return CellMaterial.AQUASOIL
		"sand":
			return CellMaterial.SAND
		"gravel":
			return CellMaterial.GRAVEL
		"peat", "carbon":
			return CellMaterial.PEAT
		"lava_rock", "lava":
			return CellMaterial.LAVA_ROCK
		"white_sand":
			return CellMaterial.WHITE_SAND
		"dark_soil":
			return CellMaterial.DARK_SOIL
		"clay":
			return CellMaterial.CLAY
		"crushed_coral", "coral_sand":
			return CellMaterial.CRUSHED_CORAL
		_:
			return CellMaterial.AQUASOIL


static func tool_is_terrain(tool: String) -> bool:
	return tool in [
		"dirt", "aquasoil", "sand", "gravel", "peat", "carbon",
		"lava_rock", "lava", "white_sand", "dark_soil", "clay",
		"crushed_coral", "coral_sand",
	]


static func tool_from_material(mat: int) -> String:
	match mat:
		CellMaterial.GRAVEL:
			return "gravel"
		CellMaterial.SAND:
			return "sand"
		CellMaterial.PEAT:
			return "peat"
		CellMaterial.LAVA_ROCK:
			return "lava_rock"
		CellMaterial.WHITE_SAND:
			return "white_sand"
		CellMaterial.DARK_SOIL:
			return "dark_soil"
		CellMaterial.CLAY:
			return "clay"
		CellMaterial.CRUSHED_CORAL:
			return "crushed_coral"
		CellMaterial.ECO_SOIL:
			return "aquasoil"
		_:
			return "aquasoil"


static func is_fallable(mat: int) -> bool:
	return mat == CellMaterial.SAND or mat == CellMaterial.GRAVEL


static func fresh_bed_settle_scale(tank_age_days: float) -> float:
	var age: float = maxf(tank_age_days, 0.0)
	var t: float = clampf(age / FRESH_BED_SETTLE_DAYS, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	return lerpf(FRESH_BED_LOFT, 1.0, t)


func _idx(cx: int, cy: int, cz: int) -> int:
	return cx + cz * cols + cy * cols * depths


func _in_bounds(cx: int, cy: int, cz: int) -> bool:
	return cx >= 0 and cz >= 0 and cy >= 0 and cx < cols and cz < depths and cy < rows


func cell_center(cx: int, cy: int, cz: int) -> Vector3:
	return Vector3(
		-half_w + (float(cx) + 0.5) * CELL_SIZE,
		y_origin + (float(cy) + 0.5) * CELL_SIZE,
		-half_d + (float(cz) + 0.5) * CELL_SIZE,
	)


func world_to_cell(pos: Vector3) -> Vector3i:
	var cx: int = int(floor((pos.x + half_w) / CELL_SIZE))
	var cy: int = int(floor((pos.y - y_origin) / CELL_SIZE))
	var cz: int = int(floor((pos.z + half_d) / CELL_SIZE))
	return Vector3i(cx, cy, cz)


func get_material(cx: int, cy: int, cz: int) -> int:
	if not _in_bounds(cx, cy, cz):
		return CellMaterial.EMPTY
	return int(materials[_idx(cx, cy, cz)])


func get_nutrient(cx: int, cy: int, cz: int) -> float:
	if not _in_bounds(cx, cy, cz):
		return 0.0
	return nutrients[_idx(cx, cy, cz)]


func _set_cell(cx: int, cy: int, cz: int, mat: int, nut: float) -> void:
	if not _in_bounds(cx, cy, cz):
		return
	var i: int = _idx(cx, cy, cz)
	materials[i] = mat
	nutrients[i] = nut


func clear_cell(cx: int, cy: int, cz: int) -> Dictionary:
	var old: Dictionary = {
		"cx": cx, "cy": cy, "cz": cz,
		"mat": get_material(cx, cy, cz),
		"nut": get_nutrient(cx, cy, cz),
	}
	_set_cell(cx, cy, cz, CellMaterial.EMPTY, 0.0)
	return old


func restore_cell(rec: Dictionary) -> void:
	var cx: int = int(rec.get("cx", -1))
	var cy: int = int(rec.get("cy", -1))
	var cz: int = int(rec.get("cz", -1))
	if not _in_bounds(cx, cy, cz):
		return
	_set_cell(cx, cy, cz, int(rec.get("mat", CellMaterial.EMPTY)), float(rec.get("nut", 0.0)))


func configure(half_width: float, half_depth: float, substrate_top_y: float,
		build_half_w: float, build_half_d: float, floor_y: float = 0.0) -> void:
	half_w = half_width
	half_d = half_depth
	y_origin = floor_y
	y_max = substrate_top_y
	_sculpt_touched_columns.clear()
	_planting_mark_strength.clear()
	_column_bed_film.clear()
	_glass_line_wet.clear()
	_dig_pit_restore.clear()
	_snail_furrow_lift.clear()
	_snail_furrow_extra.clear()
	_sand_ripple_mark.clear()
	_open_sand_foreground.clear()
	_open_sand_wedge_frac = -1.0
	_cap_grain_tilt.clear()
	_pending_glass_grain = true
	cols = maxi(1, int((build_half_w * 2.0) / CELL_SIZE))
	depths = maxi(1, int((build_half_d * 2.0) / CELL_SIZE))
	base_rows = maxi(1, int(ceil((y_max - y_origin) / CELL_SIZE)))
	rows = base_rows + EXTRA_SCULPT_ROWS
	var count: int = cols * depths * rows
	materials = PackedByteArray()
	materials.resize(count)
	materials.fill(CellMaterial.EMPTY)
	nutrients = PackedFloat32Array()
	nutrients.resize(count)
	nutrients.fill(0.0)


func populate_initial(voxel_ok: Callable, default_cap_mat: int, rng: RandomNumberGenerator,
		tank_shape: String, _bowl: Dictionary) -> void:
	# Only the bottom 2 rows are inert drainage gravel; the rest uses the
	# tank's selected substrate so settings changes are immediately visible.
	var gravel_rows: int = mini(2, base_rows)
	for cy in base_rows:
		for cx in cols:
			for cz in depths:
				var center: Vector3 = cell_center(cx, cy, cz)
				if center.y > y_max:
					continue
				if not voxel_ok.call(center.x, center.y, center.z, CELL_SIZE * 0.12):
					continue
				if tank_shape != "sphere" and cy == base_rows - 1 and rng.randf() < 0.12:
					continue
				var mat: int
				var nut: float
				if cy < gravel_rows:
					mat = CellMaterial.GRAVEL
					nut = float(BASELINE_BY_MATERIAL[CellMaterial.GRAVEL])
				else:
					mat = default_cap_mat
					nut = float(BASELINE_BY_MATERIAL.get(default_cap_mat, 0.30))
					var rel: float = float(cy - gravel_rows) / maxf(1.0, float(base_rows - gravel_rows))
					nut += rel * 0.08
				_set_cell(cx, cy, cz, mat, nut)


func column_top_cell(x: float, z: float) -> Vector3i:
	var base: Vector3i = world_to_cell(Vector3(x, y_max + CELL_SIZE * float(rows), z))
	var cx: int = clampi(base.x, 0, cols - 1)
	var cz: int = clampi(base.z, 0, depths - 1)
	for cy in range(rows - 1, -1, -1):
		if get_material(cx, cy, cz) != CellMaterial.EMPTY:
			return Vector3i(cx, cy, cz)
	return Vector3i(-1, -1, -1)


func surface_y_at(x: float, z: float) -> float:
	var top: Vector3i = column_top_cell(x, z)
	if top.x < 0:
		return 0.0
	return cell_center(top.x, top.y, top.z).y + CELL_SIZE * 0.5


func surface_material_at(x: float, z: float) -> int:
	var top: Vector3i = column_top_cell(x, z)
	if top.x < 0:
		return CellMaterial.AQUASOIL
	return get_material(top.x, top.y, top.z)


func would_replace_bed_cap(x: float, z: float) -> bool:
	var top: Vector3i = column_top_cell(x, z)
	if top.x < 0:
		return false
	var key: String = "%d,%d" % [top.x, top.z]
	return not _sculpt_touched_columns.has(key)


func place_at_column(x: float, z: float, mat: int, voxel_ok: Callable) -> Dictionary:
	var top: Vector3i = column_top_cell(x, z)
	var cx: int
	var cy: int
	var cz: int
	if top.x < 0:
		cx = clampi(world_to_cell(Vector3(x, y_max * 0.5, z)).x, 0, cols - 1)
		cz = clampi(world_to_cell(Vector3(x, y_max * 0.5, z)).z, 0, depths - 1)
		cy = 0
	else:
		cx = top.x
		cz = top.z
		cy = top.y + 1
		if cy < rows:
			var stack_center: Vector3 = cell_center(cx, cy, cz)
			if not voxel_ok.call(stack_center.x, stack_center.y, stack_center.z, CELL_SIZE * 0.12):
				cy = top.y
		else:
			cy = top.y
		var col_key: String = "%d,%d" % [cx, cz]
		if cy == top.y + 1 and not _sculpt_touched_columns.has(col_key):
			cy = top.y
	if cy >= rows:
		return {}
	var center: Vector3 = cell_center(cx, cy, cz)
	if not voxel_ok.call(center.x, center.y, center.z, CELL_SIZE * 0.12):
		return {}
	var nut: float = float(BASELINE_BY_MATERIAL.get(mat, 0.30))
	if mat == CellMaterial.PEAT:
		nut += 0.12
	# Blend nutrients at material boundaries (sand path through soil).
	for off in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var nx: int = cx + off.x
		var ny: int = cy + off.y
		var nz: int = cz + off.z
		if not _in_bounds(nx, ny, nz):
			continue
		var nm: int = get_material(nx, ny, nz)
		if nm != CellMaterial.EMPTY and nm != mat:
			var nb: float = float(BASELINE_BY_MATERIAL.get(nm, 0.20))
			nut = lerpf(nut, (nut + nb) * 0.5, 0.45)
			break
	var undo: Dictionary = {
		"cx": cx, "cy": cy, "cz": cz,
		"mat": get_material(cx, cy, cz),
		"nut": get_nutrient(cx, cy, cz),
	}
	_set_cell(cx, cy, cz, mat, nut)
	_sculpt_touched_columns["%d,%d" % [cx, cz]] = true
	return undo


func dig_at_column(x: float, z: float) -> Dictionary:
	var top: Vector3i = column_top_cell(x, z)
	if top.x < 0:
		return {}
	return clear_cell(top.x, top.y, top.z)


func place_brush(x: float, z: float, radius_cells: int, mat: int,
		voxel_ok: Callable) -> Array:
	var center: Vector3i = world_to_cell(Vector3(x, y_max * 0.5, z))
	var undos: Array = []
	for dx in range(-radius_cells, radius_cells + 1):
		for dz in range(-radius_cells, radius_cells + 1):
			if dx * dx + dz * dz > radius_cells * radius_cells:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			# Skip, never clamp: clamping folds every off-grid cell onto the edge
			# column, which then stacks many cells high against the glass.
			if not _in_bounds(cx, 0, cz):
				continue
			var wx: float = cell_center(cx, 0, cz).x
			var wz: float = cell_center(cx, 0, cz).z
			var undo: Dictionary = place_at_column(wx, wz, mat, voxel_ok)
			if not undo.is_empty():
				undos.append(undo)
	return undos


# Cichlid pit: drop the centre and stack a one-cell rim around it.
func dig_pit(x: float, z: float, radius_cells: int) -> bool:
	var center: Vector3i = world_to_cell(Vector3(x, y_max * 0.5, z))
	var r: int = clampi(radius_cells, 1, 4)
	var changed: bool = false
	for dx in range(-(r + 1), r + 2):
		for dz in range(-(r + 1), r + 2):
			var d2: int = dx * dx + dz * dz
			if d2 > (r + 1) * (r + 1) or d2 <= r * r:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0 or top_y + 1 >= rows:
				continue
			if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
				continue
			var mat: int = get_material(cx, top_y, cz)
			_set_cell(cx, top_y + 1, cz, mat, get_nutrient(cx, top_y, cz))
			_sculpt_touched_columns["%d,%d" % [cx, cz]] = true
			changed = true
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0:
				continue
			clear_cell(cx, top_y, cz)
			changed = true
	return changed


# VISUAL_TRUTH_500 #017 — gentle back-high grade when no scenario relief exists.
# Negative Z is the front glass edge; it stays lowest.
func apply_back_high_grade(slope_hint: float, cap_mat: int, form_detail: int,
		voxel_ok: Callable) -> void:
	var hint: float = clampf(slope_hint, 0.0, 1.35)
	if hint < 0.02:
		return
	var detail: int = clampi(form_detail, 0, 2)
	if detail <= 0:
		return
	var bed_h: float = maxf(y_max - y_origin, CELL_SIZE * 2.0)
	var strength: float = 0.40 if detail >= 2 else 0.28
	var rise: float = hint * bed_h * strength
	var max_rise: float = float(mini(EXTRA_SCULPT_ROWS - 1, base_rows)) * CELL_SIZE
	rise = minf(rise, max_rise)
	if rise < CELL_SIZE * 0.35:
		return
	var edge: float = CELL_SIZE * 0.55
	var front_z: float = -half_d + edge
	var back_z: float = half_d - edge
	var span: float = maxf(back_z - front_z, CELL_SIZE)
	# VISUAL_TRUTH_500 #165 — anchor grade to the lowest front-glass edge, never loft it.
	var ref_y: float = INF
	for cx in cols:
		var wx_f: float = cell_center(cx, 0, 0).x
		var wz_f: float = cell_center(cx, 0, 0).z
		var sy_f: float = surface_y_at(wx_f, wz_f)
		if sy_f > y_origin + CELL_SIZE * 0.2:
			ref_y = minf(ref_y, sy_f)
	if ref_y >= INF * 0.5:
		ref_y = surface_y_at(0.0, front_z)
	if ref_y <= y_origin + CELL_SIZE * 0.25:
		ref_y = y_max
	var front_band: float = front_z + CELL_SIZE * 0.55
	var use_mat: int = cap_mat if cap_mat > CellMaterial.EMPTY else CellMaterial.AQUASOIL
	for cx in cols:
		for cz in depths:
			var wx: float = cell_center(cx, 0, cz).x
			var wz: float = cell_center(cx, 0, cz).z
			var t_lin: float = clampf((wz - front_z) / span, 0.0, 1.0)
			var t: float = t_lin * t_lin * (3.0 - 2.0 * t_lin)
			var back_bonus: float = 0.0
			# VISUAL_TRUTH_500 #157 — rear 20 % banks a touch higher on the back glass.
			if t_lin >= 0.80:
				var bk: float = (t_lin - 0.80) / 0.20
				bk = bk * bk * (3.0 - 2.0 * bk)
				var bk_scale: float = 0.55 if detail >= 2 else 0.38
				back_bonus = hint * CELL_SIZE * bk_scale * bk
			var target: float = ref_y + rise * t + back_bonus
			if wz <= front_band:
				target = minf(target, surface_y_at(wx, wz))
			_reshape_column_to_surface(wx, wz, target, use_mat, voxel_ok)


# VISUAL_TRUTH_500 #174 — one-cell grain ring so hardscape bases sit in the bed.
func add_hardscape_skirt(center_x: float, center_z: float, radius: float, mat: int,
		sculpt_ok: Callable) -> int:
	if mat <= CellMaterial.EMPTY or radius < CELL_SIZE * 0.2:
		return 0
	var inner_r: float = maxf(radius, CELL_SIZE * 0.35)
	var outer_r: float = inner_r + CELL_SIZE * 1.02
	var r2_inner: float = inner_r * inner_r
	var r2_outer: float = outer_r * outer_r
	var center_cell: Vector3i = world_to_cell(Vector3(center_x, y_max * 0.5, center_z))
	var reach: int = int(ceil(outer_r / CELL_SIZE)) + 1
	var placed: int = 0
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cx: int = center_cell.x + dx
			var cz: int = center_cell.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var wx: float = cell_center(cx, 0, cz).x
			var wz: float = cell_center(cx, 0, cz).z
			var ddx: float = wx - center_x
			var ddz: float = wz - center_z
			var d2: float = ddx * ddx + ddz * ddz
			if d2 < r2_inner or d2 > r2_outer:
				continue
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0 or top_y + 1 >= rows:
				continue
			if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
				continue
			var stack_c: Vector3 = cell_center(cx, top_y + 1, cz)
			if not sculpt_ok.call(stack_c.x, stack_c.y, stack_c.z, CELL_SIZE * 0.12):
				continue
			var nut: float = float(BASELINE_BY_MATERIAL.get(mat, 0.30))
			_set_cell(cx, top_y + 1, cz, mat, nut)
			_sculpt_touched_columns["%d,%d" % [cx, cz]] = true
			placed += 1
	return placed


func _reshape_column_to_surface(x: float, z: float, target_surface_y: float,
		cap_mat: int, voxel_ok: Callable) -> void:
	var guard: int = 0
	while guard < rows + 4:
		guard += 1
		var top: Vector3i = column_top_cell(x, z)
		if top.x < 0:
			break
		var surf: float = cell_center(top.x, top.y, top.z).y + CELL_SIZE * 0.5
		if surf < target_surface_y - CELL_SIZE * 0.30:
			var ny: int = top.y + 1
			if ny >= rows:
				break
			var stack_c: Vector3 = cell_center(top.x, ny, top.z)
			if not voxel_ok.call(stack_c.x, stack_c.y, stack_c.z, CELL_SIZE * 0.12):
				break
			var nut: float = float(BASELINE_BY_MATERIAL.get(cap_mat, 0.30))
			_set_cell(top.x, ny, top.z, cap_mat, nut)
			_sculpt_touched_columns["%d,%d" % [top.x, top.z]] = true
		elif surf > target_surface_y + CELL_SIZE * 0.30:
			var mat: int = get_material(top.x, top.y, top.z)
			if mat == CellMaterial.GRAVEL:
				break
			clear_cell(top.x, top.y, top.z)
		else:
			break


func apply_relief_preset(mode: String, x: float, z: float, radius_cells: int,
		mat: int, voxel_ok: Callable) -> void:
	var r: int = clampi(radius_cells, 1, 6)
	match mode:
		"hill":
			place_brush(x, z, r, mat, voxel_ok)
			place_brush(x, z, maxi(1, r - 2), mat, voxel_ok)
		"valley":
			dig_pit(x, z, r)
		"terrace":
			var span: float = float(r) * CELL_SIZE * 2.4
			for step in 3:
				_stack_disc(x, z - span + float(step) * span, maxi(1, r - step), step + 1, mat)
			_place_terrace_retaining(x, z, r, voxel_ok)
		"worn_path":
			var path_seed: int = absi(int(x * 912.0) ^ int(z * 577.0) ^ r)
			carve_worn_sand_path(voxel_ok, path_seed, mat, x, z, r)
		"island":
			_stack_disc(x, z, r, 2, mat)
			for i in 8:
				var ang: float = float(i) / 8.0 * TAU
				var px: float = x + cos(ang) * float(r + 2) * CELL_SIZE
				var pz: float = z + sin(ang) * float(r + 2) * CELL_SIZE
				dig_brush(px, pz, 1)
		"dig":
			dig_brush(x, z, r)
		_:
			place_brush(x, z, r, mat, voxel_ok)


func _column_top_y(cx: int, cz: int) -> int:
	for cy in range(rows - 1, -1, -1):
		if get_material(cx, cy, cz) != CellMaterial.EMPTY:
			return cy
	return -1


func _stack_disc(x: float, z: float, radius_cells: int, layers: int, mat: int) -> void:
	var center: Vector3i = world_to_cell(Vector3(x, y_max * 0.5, z))
	var r: int = maxi(1, radius_cells)
	var n_layers: int = clampi(layers, 1, 4)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var top_y: int = _column_top_y(cx, cz)
			var use_mat: int = mat if mat > CellMaterial.EMPTY else CellMaterial.AQUASOIL
			for layer in n_layers:
				var ny: int = top_y + 1 + layer
				if ny < 0 or ny >= rows:
					continue
				_set_cell(cx, ny, cz, use_mat, float(BASELINE_BY_MATERIAL.get(use_mat, 0.2)))
			_sculpt_touched_columns["%d,%d" % [cx, cz]] = true


func dig_brush(x: float, z: float, radius_cells: int) -> Array:
	var center: Vector3i = world_to_cell(Vector3(x, y_max * 0.5, z))
	var undos: Array = []
	for dx in range(-radius_cells, radius_cells + 1):
		for dz in range(-radius_cells, radius_cells + 1):
			if dx * dx + dz * dz > radius_cells * radius_cells:
				continue
			var wx: float = cell_center(
				clampi(center.x + dx, 0, cols - 1), 0,
				clampi(center.z + dz, 0, depths - 1)).x
			var wz: float = cell_center(
				clampi(center.x + dx, 0, cols - 1), 0,
				clampi(center.z + dz, 0, depths - 1)).z
			var undo: Dictionary = dig_at_column(wx, wz)
			if not undo.is_empty() and int(undo.get("mat", CellMaterial.EMPTY)) \
					!= CellMaterial.EMPTY:
				undos.append(undo)
	return undos


# Basic granular physics — sand / gravel fall down (and slightly sideways into
# gaps) until supported. Runs to stability after each sculpt edit.
func settle_gravity(voxel_ok: Callable) -> bool:
	var moved_any: bool = false
	for _iteration in rows * 2:
		var moved_step: bool = false
		for cy in range(rows - 1, 0, -1):
			for cx in cols:
				for cz in depths:
					if _try_fall_cell(cx, cy, cz, voxel_ok):
						moved_step = true
		if not moved_step:
			break
		moved_any = true
	return moved_any


func _try_fall_cell(cx: int, cy: int, cz: int, voxel_ok: Callable) -> bool:
	var mat: int = get_material(cx, cy, cz)
	if not is_fallable(mat):
		return false
	var nut: float = get_nutrient(cx, cy, cz)
	var dests: Array[Vector3i] = [
		Vector3i(cx, cy - 1, cz),
		Vector3i(cx - 1, cy - 1, cz),
		Vector3i(cx + 1, cy - 1, cz),
		Vector3i(cx, cy - 1, cz - 1),
		Vector3i(cx, cy - 1, cz + 1),
	]
	for dest: Vector3i in dests:
		if not _in_bounds(dest.x, dest.y, dest.z):
			continue
		if get_material(dest.x, dest.y, dest.z) != CellMaterial.EMPTY:
			continue
		var center: Vector3 = cell_center(dest.x, dest.y, dest.z)
		if not voxel_ok.call(center.x, center.y, center.z, CELL_SIZE * 0.12):
			continue
		_set_cell(cx, cy, cz, CellMaterial.EMPTY, 0.0)
		_set_cell(dest.x, dest.y, dest.z, mat, nut)
		return true
	return false


func sample_column_nutrients(x: float, z: float) -> Dictionary:
	var top: Vector3i = column_top_cell(x, z)
	if top.x < 0:
		return {"surface": 0.15, "leak": 0.0001, "mat": CellMaterial.GRAVEL}
	var sum: float = 0.0
	var weight: float = 0.0
	var leak: float = 0.0
	var surface_mat: int = CellMaterial.GRAVEL
	var surface_is_gravel_cap: bool = false
	for i in 3:
		var cy: int = top.y - i
		if cy < 0:
			break
		var mat: int = get_material(top.x, cy, top.z)
		if mat == CellMaterial.EMPTY:
			break
		if i == 0:
			surface_mat = mat
			surface_is_gravel_cap = mat == CellMaterial.GRAVEL
		# Walstad cap: gravel surface blocks upward nutrient bleed from soil below.
		if surface_is_gravel_cap and i > 0:
			break
		var w: float = 1.0 / float(i + 1)
		sum += get_nutrient(top.x, cy, top.z) * w
		weight += w
		leak = maxf(leak, float(LEAK_BY_MATERIAL.get(mat, 0.0)))
	var surface: float = sum / maxf(weight, 1.0)
	return {"surface": surface, "leak": leak, "mat": surface_mat}


func count_exposed_peat() -> int:
	var n: int = 0
	for cx in cols:
		for cz in depths:
			var top: Vector3i = column_top_cell(
				cell_center(cx, 0, cz).x, cell_center(cx, 0, cz).z)
			if top.x >= 0 and get_material(top.x, top.y, top.z) == CellMaterial.PEAT:
				n += 1
	return n


func sync_nutrients_to_substrate(grid: SubstrateGrid) -> void:
	if grid == null:
		return
	# First sync for this grid snaps the field to the terrain; later syncs only
	# move each cell's baseline (see SubstrateGrid.cell_baseline).
	var first: bool = grid.cell_baseline.is_empty()
	for x in grid.cells_x:
		for z in grid.cells_z:
			var wx: float = grid.origin.x + (float(x) + 0.5) * grid.cell_size
			var wz: float = grid.origin.z + (float(z) + 0.5) * grid.cell_size
			var sample: Dictionary = sample_column_nutrients(wx, wz)
			grid.set_cell_baseline(x, z,
				clampf(float(sample["surface"]), 0.0, SubstrateGrid.NUTRIENT_MAX), first)


func material_color(mat: int, cy: int, cx: int, cz: int) -> Color:
	if mat == CellMaterial.EMPTY:
		return Color.BLACK
	var ramp: Array = DISPLAY_RAMP.get(mat, DISPLAY_RAMP[CellMaterial.AQUASOIL])
	# Shade by depth within this column (surface = bright, buried = deep tint).
	var top: Vector3i = column_top_cell(
		cell_center(cx, cy, cz).x, cell_center(cx, cy, cz).z)
	var depth_in_col: float = 0.0
	if top.x >= 0 and top.y >= cy:
		depth_in_col = float(top.y - cy) / maxf(1.0, float(top.y + 1))
	if is_fallable(mat) and top.x >= 0 and cy >= maxi(0, top.y - 2):
		depth_in_col = minf(depth_in_col, 0.08)
	var cell_hash: int = absi(cx * 73856093 ^ cz * 19349663 ^ cy * 83492791)
	# Smooth spatial drift across the ramp instead of uncorrelated per-cell jumps,
	# so the substrate floor reads as a continuous bed rather than checkerboard tiles.
	var drift: float = 0.5 + 0.32 * sin(float(cx) * 0.42 + float(cz) * 0.27) \
		+ 0.18 * cos(float(cx) * 0.23 - float(cz) * 0.49 + float(cy) * 0.7)
	var max_idx: int = maxi(0, ramp.size() - 1)
	if mat == CellMaterial.DARK_SOIL and cell_hash % 17 != 0:
		max_idx = mini(max_idx, 2)
	var ramp_pos: float = clampf(drift * float(max_idx), 0.0, float(max_idx))
	var lo: int = int(floor(ramp_pos))
	var hi: int = mini(lo + 1, max_idx)
	var color: Color = (ramp[lo] as Color).lerp(ramp[hi] as Color, ramp_pos - float(lo))
	# Quantize gently into ~6 tonal steps so MultiMesh buckets stay compact.
	color = Color(
		snappedf(color.r, 0.025),
		snappedf(color.g, 0.025),
		snappedf(color.b, 0.025),
		1.0)
	color = color.darkened(depth_in_col * (0.04 if mat == CellMaterial.CLAY else 0.14))
	var jitter_span: float = 0.010 if mat == CellMaterial.CLAY else 0.026
	var jitter: float = float(cell_hash % 7) / 7.0 * jitter_span - jitter_span * 0.5
	color = color.lightened(jitter)
	if top.x >= 0 and cy == top.y:
		var col_key: String = _column_key(cx, cz)
		var mark: float = float(_planting_mark_strength.get(col_key, 0.0))
		if mark > 0.001:
			color = color.darkened(mark * 0.16)
		var film: float = _bed_film_at(cx, cz)
		if film < 0.98:
			color = color.lightened((1.0 - film) * 0.11)
		var wet_glass: float = float(_glass_line_wet.get(col_key, 0.0))
		if wet_glass > 0.001:
			color = color.darkened(wet_glass * 0.11)
	return _blend_neighbor_material_color(cx, cy, cz, mat, color)


func _surface_tint(mat: int) -> Color:
	var ramp: Array = DISPLAY_RAMP.get(mat, DISPLAY_RAMP[CellMaterial.AQUASOIL])
	return ramp[0] if not ramp.is_empty() else Color.GRAY


func _blend_neighbor_material_color(cx: int, cy: int, cz: int, mat: int, base: Color) -> Color:
	var blend: Color = Color.BLACK
	var n: int = 0
	for off in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
		var nx: int = cx + off.x
		var ny: int = cy + off.y
		var nz: int = cz + off.z
		if not _in_bounds(nx, ny, nz):
			continue
		var nm: int = get_material(nx, ny, nz)
		if nm == CellMaterial.EMPTY or nm == mat:
			continue
		blend += _surface_tint(nm)
		n += 1
	if n <= 0:
		return base
	blend /= float(n)
	return base.lerp(blend, 0.32)


func material_shader_id(mat: int) -> int:
	return mat


func build_render_buckets(y_max_limit: float, _caustic_rows_from_top: int,
		voxel_ok: Callable) -> Dictionary:
	var buckets: Dictionary = {}
	for cy in rows:
		for cx in cols:
			for cz in depths:
				var mat: int = get_material(cx, cy, cz)
				if mat == CellMaterial.EMPTY:
					continue
				var center: Vector3 = cell_center(cx, cy, cz)
				if not voxel_ok.call(center.x, center.y, center.z, CELL_SIZE * 0.12):
					continue
				# Caustics only on the exposed surface cell — not the row below.
				# Putting caustic on the subsurface cap row left a visible seam (dark
				# gap) on vertical faces where opaque gravel meets caustic soil.
				var top_cell: Vector3i = column_top_cell(center.x, center.z)
				var is_caustic: bool = false
				if mat != CellMaterial.SAND and mat != CellMaterial.GRAVEL:
					if top_cell.x >= 0 and cy == top_cell.y:
						# Only the exposed cap gets caustics — not cells covered by sculpt above.
						var open_to_water: bool = get_material(cx, cy + 1, cz) == CellMaterial.EMPTY
						is_caustic = open_to_water and center.y <= y_max_limit + CELL_SIZE * 0.5 \
							and cy < base_rows
				var color: Color = material_color(mat, cy, cx, cz)
				var mat_id: int = material_shader_id(mat)
				var bucket_key: String = "%d_%d_%d" % [mat, 1 if is_caustic else 0, color.to_rgba32()]
				if not buckets.has(bucket_key):
					buckets[bucket_key] = {
						"transforms": [],
						"caustic": is_caustic,
						"color": color,
						"material_id": mat_id,
					}
				buckets[bucket_key]["transforms"].append(center)
	return buckets


func save_dimensions_match(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var sc: int = int(d.get("cols", 0))
	var sd: int = int(d.get("depths", 0))
	var sr: int = int(d.get("rows", 0))
	if sc != cols or sd != depths or sr != rows:
		return false
	if not is_equal_approx(float(d.get("half_w", half_w)), half_w):
		return false
	if not is_equal_approx(float(d.get("half_d", half_d)), half_d):
		return false
	if not is_equal_approx(float(d.get("y_max", y_max)), y_max):
		return false
	if not is_equal_approx(float(d.get("y_origin", y_origin)), y_origin):
		return false
	var count: int = sc * sd * sr
	var mat_arr: Array = d.get("materials", [])
	var nut_arr: Array = d.get("nutrients", [])
	return mat_arr.size() >= count and nut_arr.size() >= count


# When the tank grew since the save was written, replacing the whole grid would
# leave bare floor in the expanded region. Overlay saved sculpt onto the
# freshly-built bed instead (same strategy as SubstrateGrid.apply_save_dict).
func overlay_save_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var saved := TerrainVoxelGrid.new()
	if not saved.apply_save_dict(d):
		return false
	for cy in rows:
		for cx in cols:
			for cz in depths:
				var center: Vector3 = cell_center(cx, cy, cz)
				if center.y > y_max + CELL_SIZE * 0.25:
					continue
				var si: Vector3i = saved.world_to_cell(center)
				if not saved._in_bounds(si.x, si.y, si.z):
					continue
				var sm: int = saved.get_material(si.x, si.y, si.z)
				if sm == CellMaterial.EMPTY:
					continue
				_set_cell(cx, cy, cz, sm, saved.get_nutrient(si.x, si.y, si.z))
	return true


func to_save_dict() -> Dictionary:
	return {
		"half_w": half_w,
		"half_d": half_d,
		"y_max": y_max,
		"y_origin": y_origin,
		"cols": cols,
		"depths": depths,
		"rows": rows,
		"base_rows": base_rows,
		"materials": Array(materials),
		"nutrients": Array(nutrients),
	}


func apply_save_dict(d: Dictionary) -> bool:
	if d.is_empty():
		return false
	var sc: int = int(d.get("cols", 0))
	var sd: int = int(d.get("depths", 0))
	var sr: int = int(d.get("rows", 0))
	if sc <= 0 or sd <= 0 or sr <= 0:
		return false
	cols = sc
	depths = sd
	rows = sr
	base_rows = int(d.get("base_rows", base_rows))
	half_w = float(d.get("half_w", half_w))
	half_d = float(d.get("half_d", half_d))
	y_max = float(d.get("y_max", y_max))
	y_origin = float(d.get("y_origin", 0.0))
	var count: int = cols * depths * rows
	var mat_arr: Array = d.get("materials", [])
	var nut_arr: Array = d.get("nutrients", [])
	if mat_arr.size() < count or nut_arr.size() < count:
		return false
	materials = PackedByteArray()
	materials.resize(count)
	nutrients = PackedFloat32Array()
	nutrients.resize(count)
	for i in count:
		materials[i] = int(mat_arr[i])
		nutrients[i] = float(nut_arr[i])
	return true


func _column_key(cx: int, cz: int) -> String:
	return "%d,%d" % [cx, cz]


func _bed_film_at(cx: int, cz: int) -> float:
	return clampf(float(_column_bed_film.get(_column_key(cx, cz), 1.0)), 0.0, 1.0)


func tick_bed_surface(sim_day_dt: float) -> void:
	if sim_day_dt <= 0.0:
		return
	var fade: float = sim_day_dt / PLANTING_MARK_FADE_DAYS
	if fade > 0.0 and not _planting_mark_strength.is_empty():
		var stale: Array[String] = []
		for key: String in _planting_mark_strength.keys():
			var next: float = float(_planting_mark_strength[key]) - fade
			if next <= 0.01:
				stale.append(key)
			else:
				_planting_mark_strength[key] = next
		for key in stale:
			_planting_mark_strength.erase(key)
	var regrow: float = sim_day_dt * BED_FILM_REGROW_PER_DAY
	if regrow > 0.0 and not _column_bed_film.is_empty():
		var healed: Array[String] = []
		for key: String in _column_bed_film.keys():
			var next_film: float = minf(1.0, float(_column_bed_film[key]) + regrow)
			if next_film >= 0.995:
				healed.append(key)
			else:
				_column_bed_film[key] = next_film
		for key in healed:
			_column_bed_film.erase(key)
	_tick_dig_pit_relax(sim_day_dt)
	_tick_snail_furrow_fade(sim_day_dt)
	_tick_cap_grain_tilt_fade(sim_day_dt)


func _is_sand_cap_mat(mat: int) -> bool:
	return mat == CellMaterial.SAND or mat == CellMaterial.WHITE_SAND \
		or mat == CellMaterial.CRUSHED_CORAL


func _soil_under_sand_mat(cx: int, top_y: int, cz: int) -> int:
	if top_y <= 0:
		return CellMaterial.EMPTY
	var below: int = get_material(cx, top_y - 1, cz)
	if below == CellMaterial.EMPTY or below == CellMaterial.GRAVEL:
		return CellMaterial.EMPTY
	if _is_sand_cap_mat(below):
		return CellMaterial.EMPTY
	return below


func _stack_substrate_cell(cx: int, cz: int, mat: int, nut: float) -> bool:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0 or top_y + 1 >= rows:
		return false
	if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
		return false
	if mat <= CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
		return false
	_set_cell(cx, top_y + 1, cz, mat, nut)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	return true


func _clear_cap_cell_if_not_gravel(cx: int, cz: int) -> bool:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return false
	var mat: int = get_material(cx, top_y, cz)
	if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
		return false
	clear_cell(cx, top_y, cz)
	return true


func _flow_sample_magnitude(flow_sampler: Callable, wx: float, wz: float) -> float:
	if not flow_sampler.is_valid():
		return 0.0
	var sample: Variant = flow_sampler.call(wx, wz)
	if sample is Vector2:
		return (sample as Vector2).length()
	if sample is Vector3:
		var v3: Vector3 = sample as Vector3
		return Vector2(v3.x, v3.z).length()
	return absf(float(sample))


func _tick_dig_pit_relax(sim_day_dt: float) -> void:
	if sim_day_dt <= 0.0 or _dig_pit_restore.is_empty():
		return
	var stale: Array[String] = []
	for key: String in _dig_pit_restore.keys():
		var rec: Dictionary = _dig_pit_restore[key]
		var left: int = int(rec.get("left", 0))
		if left <= 0:
			stale.append(key)
			continue
		var acc: float = float(rec.get("acc", 0.0)) + sim_day_dt * DIG_PIT_RELAX_PER_DAY
		var parts: PackedStringArray = key.split(",")
		if parts.size() < 2:
			stale.append(key)
			continue
		var cx: int = int(parts[0])
		var cz: int = int(parts[1])
		while acc >= 1.0 and left > 0:
			if not _refill_dig_pit_cell(cx, cz):
				acc = 0.0
				break
			left -= 1
			acc -= 1.0
		if left <= 0:
			stale.append(key)
		else:
			_dig_pit_restore[key] = {"left": left, "acc": acc}
	for key in stale:
		_dig_pit_restore.erase(key)


func _refill_dig_pit_cell(cx: int, cz: int) -> bool:
	var top_y: int = _column_top_y(cx, cz)
	var mat: int = CellMaterial.AQUASOIL
	var nut: float = float(BASELINE_BY_MATERIAL.get(mat, 0.30))
	if top_y >= 0:
		var cap: int = get_material(cx, top_y, cz)
		if cap != CellMaterial.EMPTY and cap != CellMaterial.GRAVEL:
			mat = cap
			nut = get_nutrient(cx, top_y, cz)
	return _stack_substrate_cell(cx, cz, mat, nut)


func _tick_snail_furrow_fade(sim_day_dt: float) -> void:
	if sim_day_dt <= 0.0 or _snail_furrow_lift.is_empty():
		return
	var fade: float = sim_day_dt * SNAIL_FURROW_DECAY_PER_DAY
	var cleared_keys: Array[String] = []
	for key: String in _snail_furrow_lift.keys():
		var lift: float = maxf(0.0, float(_snail_furrow_lift[key]) - fade)
		if lift <= 0.04:
			var parts: PackedStringArray = key.split(",")
			if parts.size() >= 2:
				_clear_snail_furrow_cell(int(parts[0]), int(parts[1]))
			cleared_keys.append(key)
		else:
			_snail_furrow_lift[key] = lift
	for key in cleared_keys:
		_snail_furrow_lift.erase(key)
		_snail_furrow_extra.erase(key)


func _clear_snail_furrow_cell(cx: int, cz: int) -> void:
	var key: String = _column_key(cx, cz)
	var extra_y: int = int(_snail_furrow_extra.get(key, -1))
	if extra_y < 0:
		return
	if not _in_bounds(cx, extra_y, cz):
		_snail_furrow_extra.erase(key)
		return
	var mat: int = get_material(cx, extra_y, cz)
	if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
		_snail_furrow_extra.erase(key)
		return
	clear_cell(cx, extra_y, cz)
	_snail_furrow_extra.erase(key)


func _stamp_snail_furrow_cell(cx: int, cz: int, lift_strength: float) -> bool:
	if lift_strength < 0.12:
		return false
	var key: String = _column_key(cx, cz)
	if _snail_furrow_extra.has(key):
		_snail_furrow_lift[key] = maxf(float(_snail_furrow_lift.get(key, 0.0)), lift_strength)
		return false
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return false
	var cap: int = get_material(cx, top_y, cz)
	if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
		return false
	var nut: float = get_nutrient(cx, top_y, cz)
	if not _stack_substrate_cell(cx, cz, cap, nut):
		return false
	_snail_furrow_extra[key] = top_y + 1
	_snail_furrow_lift[key] = lift_strength
	return true


# VISUAL_TRUTH_500 #145 — fish digging leaves crater cells that relax over days.
func stamp_dig_pit(wx: float, wz: float, radius_cells: int, depth_cells: int) -> int:
	var r: int = clampi(radius_cells, 1, 5)
	var depth: int = clampi(depth_cells, 1, 4)
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var removed: int = 0
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			if dx * dx + dz * dz > r * r:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var falloff: float = 1.0 - sqrt(float(dx * dx + dz * dz)) / maxf(1.0, float(r))
			var col_depth: int = maxi(1, int(round(float(depth) * falloff)))
			var cleared: int = 0
			for _layer in col_depth:
				var top_y: int = _column_top_y(cx, cz)
				if top_y < 0:
					break
				var mat: int = get_material(cx, top_y, cz)
				if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
					break
				clear_cell(cx, top_y, cz)
				cleared += 1
			if cleared > 0:
				removed += cleared
				var key: String = _column_key(cx, cz)
				var rec: Dictionary = _dig_pit_restore.get(key, {"left": 0, "acc": 0.0})
				rec["left"] = int(rec.get("left", 0)) + cleared
				_dig_pit_restore[key] = rec
	return removed


# VISUAL_TRUTH_500 #148 — strong flow wears sand cap through to soil beneath.
func apply_flow_cap_erosion(flow_sampler: Callable, strength: float) -> int:
	if strength <= 0.0:
		return 0
	var eroded: int = 0
	for cx in cols:
		for cz in depths:
			var col_c: Vector3 = cell_center(cx, 0, cz)
			var flow_mag: float = _flow_sample_magnitude(flow_sampler, col_c.x, col_c.z)
			if flow_mag < FLOW_CAP_ERODE_THRESHOLD:
				continue
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0:
				continue
			var cap: int = get_material(cx, top_y, cz)
			if not _is_sand_cap_mat(cap):
				continue
			var wear: float = clampf((flow_mag - FLOW_CAP_ERODE_THRESHOLD) * strength, 0.0, 1.0)
			if wear < 0.08:
				continue
			var soil: int = _soil_under_sand_mat(cx, top_y, cz)
			if soil != CellMaterial.EMPTY and wear >= 0.22:
				var nut: float = get_nutrient(cx, top_y - 1, cz)
				_set_cell(cx, top_y, cz, soil, nut)
				_sculpt_touched_columns[_column_key(cx, cz)] = true
				eroded += 1
			elif wear >= 0.55 and top_y > 0:
				var cleared: Dictionary = clear_cell(cx, top_y, cz)
				if int(cleared.get("mat", CellMaterial.EMPTY)) != CellMaterial.EMPTY:
					eroded += 1
	return eroded


# VISUAL_TRUTH_500 #150 — mature rosette crowns lift a subtle ring in the bed.
func stamp_rosette_root_lift(wx: float, wz: float, crown_radius_cells: int) -> int:
	var crown_r: int = clampi(crown_radius_cells, 1, 5)
	var inner_r2: int = maxi(1, crown_r) * maxi(1, crown_r)
	var outer_r: int = crown_r + 1
	var outer_r2: int = outer_r * outer_r
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var reach: int = outer_r + 1
	var lifted: int = 0
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var d2: int = dx * dx + dz * dz
			if d2 <= inner_r2 or d2 > outer_r2:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0:
				continue
			var cap: int = get_material(cx, top_y, cz)
			if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
				continue
			var ring_t: float = float(d2 - inner_r2) / maxf(1.0, float(outer_r2 - inner_r2))
			if ring_t > 0.72:
				continue
			var nut: float = minf(get_nutrient(cx, top_y, cz) + 0.03, 1.0)
			if _stack_substrate_cell(cx, cz, cap, nut):
				lifted += 1
	return lifted


# VISUAL_TRUTH_500 #151 — faint snail ridge furrows at dawn, smooth by midday.
func apply_dawn_snail_furrows(hour_of_day: float, snail_count: int) -> int:
	var changed: int = 0
	if snail_count <= 0:
		return changed
	var hour: float = fposmod(hour_of_day, 24.0)
	if hour >= SNAIL_FURROW_DAWN_START_H and hour < SNAIL_FURROW_DAWN_END_H:
		var span: float = SNAIL_FURROW_DAWN_END_H - SNAIL_FURROW_DAWN_START_H
		var t_dawn: float = clampf((hour - SNAIL_FURROW_DAWN_START_H) / span, 0.0, 1.0)
		var lift: float = sin(t_dawn * PI) * clampf(float(snail_count) / 12.0, 0.15, 1.0)
		var row_count: int = clampi(snail_count, 1, mini(5, depths))
		for row_i in row_count:
			var cz: int = clampi(int(float((row_i + 1) * depths) / float(row_count + 1)), 1, depths - 2)
			var phase: int = row_i * 2
			for cx in range(2, cols - 2, 2):
				if (cx + phase) % 3 != 0:
					continue
				if _stamp_snail_furrow_cell(cx, cz, lift):
					changed += 1
	else:
		var fade_step: float = 0.28 if hour >= SNAIL_FURROW_DAWN_END_H and hour < 18.0 else 0.08
		for key: String in _snail_furrow_lift.keys():
			var lift_now: float = maxf(0.0, float(_snail_furrow_lift[key]) - fade_step)
			if lift_now <= 0.04:
				var parts: PackedStringArray = key.split(",")
				if parts.size() >= 2:
					_clear_snail_furrow_cell(int(parts[0]), int(parts[1]))
				_snail_furrow_lift.erase(key)
				changed += 1
			else:
				_snail_furrow_lift[key] = lift_now
	return changed


func _repose_neighbor_ok(cx: int, cz: int, target_top_y: int) -> bool:
	if target_top_y < 0:
		return false
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx: int = cx + off.x
		var nz: int = cz + off.y
		if not _in_bounds(nx, 0, nz):
			continue
		var ny: int = _column_top_y(nx, nz)
		if ny < 0:
			continue
		if absi(ny - target_top_y) > REPOSE_MAX_STEP_CELLS:
			return false
	return true


func _column_top_fallable_y(cx: int, cz: int) -> int:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return -1
	if is_fallable(get_material(cx, top_y, cz)):
		return top_y
	for cy in range(top_y - 1, -1, -1):
		var mat: int = get_material(cx, cy, cz)
		if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
			break
		if is_fallable(mat):
			return cy
	return -1


func _repose_downhill_neighbor(cx: int, cz: int) -> Vector2i:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return Vector2i(-1, -1)
	var fall_y: int = _column_top_fallable_y(cx, cz)
	if fall_y < 0:
		return Vector2i(-1, -1)
	var best: Vector2i = Vector2i(-1, -1)
	var best_ny: int = top_y
	for off: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx: int = cx + off.x
		var nz: int = cz + off.y
		if not _in_bounds(nx, 0, nz):
			continue
		var ny: int = _column_top_y(nx, nz)
		if ny < 0:
			continue
		if top_y - ny <= REPOSE_MAX_STEP_CELLS:
			continue
		if ny < best_ny:
			best_ny = ny
			best = Vector2i(nx, nz)
	return best


# VISUAL_TRUTH_500 #172 — relax slopes steeper than one cell; emit trickle specs.
func tick_angle_of_repose(dt_days: float, voxel_ok: Callable) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	if dt_days <= 0.0:
		return events
	var budget: int = maxi(0, int(floor(dt_days * REPOSE_TRICKLE_PER_DAY)))
	if budget <= 0:
		return events
	for _pass in budget:
		var moved: bool = false
		for cx in cols:
			for cz in depths:
				if _repose_trickle_one(cx, cz, voxel_ok, events):
					moved = true
					break
			if moved:
				break
		if not moved:
			break
	return events


func _repose_trickle_one(cx: int, cz: int, voxel_ok: Callable,
		events: Array[Dictionary]) -> bool:
	var fall_y: int = _column_top_fallable_y(cx, cz)
	if fall_y < 0:
		return false
	var downhill: Vector2i = _repose_downhill_neighbor(cx, cz)
	if downhill.x < 0:
		return false
	var nx: int = downhill.x
	var nz: int = downhill.y
	var dest_top: int = _column_top_y(nx, nz)
	if dest_top < 0:
		return false
	var dest_y: int = dest_top + 1
	if dest_y >= rows:
		return false
	if get_material(nx, dest_y, nz) != CellMaterial.EMPTY:
		return false
	var mat: int = get_material(cx, fall_y, cz)
	var nut: float = get_nutrient(cx, fall_y, cz)
	var dest_c: Vector3 = cell_center(nx, dest_y, nz)
	if not voxel_ok.call(dest_c.x, dest_c.y, dest_c.z, CELL_SIZE * 0.12):
		return false
	var from_c: Vector3 = cell_center(cx, fall_y, cz)
	_set_cell(cx, fall_y, cz, CellMaterial.EMPTY, 0.0)
	_set_cell(nx, dest_y, nz, mat, nut)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	_sculpt_touched_columns[_column_key(nx, nz)] = true
	events.append({
		"from_pos": from_c,
		"to_pos": dest_c,
		"mat": mat,
	})
	return true


# VISUAL_TRUTH_500 #152 — periodic sand ripples aligned to outflow direction.
func apply_flow_sand_ripples(flow_dir: Vector2, strength: float) -> int:
	if strength <= 0.02:
		return 0
	var dir: Vector2 = flow_dir
	if dir.length_squared() < 0.0001:
		dir = Vector2(0.0, 1.0)
	else:
		dir = dir.normalized()
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var wave_len: float = maxf(FLOW_SAND_RIPPLE_WAVE, CELL_SIZE * 1.6)
	var sculpted: int = 0
	var touched: Dictionary = {}
	for cx in cols:
		for cz in depths:
			var col_c: Vector3 = cell_center(cx, 0, cz)
			var phase: float = (col_c.x * perp.x + col_c.z * perp.y) / wave_len
			var wave: float = sin(phase * TAU) * strength
			var desired: int = 0
			if wave > 0.22:
				desired = 1
			elif wave < -0.22:
				desired = -1
			var key: String = _column_key(cx, cz)
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 0:
				continue
			var cap: int = get_material(cx, top_y, cz)
			if not _is_sand_cap_mat(cap):
				_sand_ripple_mark.erase(key)
				continue
			var mark: int = int(_sand_ripple_mark.get(key, 0))
			if desired == mark:
				touched[key] = true
				continue
			if mark == -1 and desired >= 0:
				var nut_fill: float = float(BASELINE_BY_MATERIAL.get(cap, 0.10))
				if _stack_substrate_cell(cx, cz, cap, nut_fill):
					_sand_ripple_mark.erase(key)
					mark = 0
					sculpted += 1
					top_y = _column_top_y(cx, cz)
					if top_y < 0:
						touched[key] = true
						continue
					cap = get_material(cx, top_y, cz)
			if mark == 1 and desired <= 0:
				if _clear_cap_cell_if_not_gravel(cx, cz):
					_sand_ripple_mark.erase(key)
					mark = 0
					sculpted += 1
					top_y = _column_top_y(cx, cz)
					if top_y < 0:
						touched[key] = true
						continue
					cap = get_material(cx, top_y, cz)
			if desired == 1 and mark == 0:
				var nut: float = get_nutrient(cx, top_y, cz)
				if _repose_neighbor_ok(cx, cz, top_y + 1) \
						and _stack_substrate_cell(cx, cz, cap, nut):
					_sand_ripple_mark[key] = 1
					sculpted += 1
			elif desired == -1 and mark == 0:
				if top_y > 0 and _repose_neighbor_ok(cx, cz, top_y - 1) \
						and _clear_cap_cell_if_not_gravel(cx, cz):
					_sand_ripple_mark[key] = -1
					sculpted += 1
			elif desired == 0 and mark != 0:
				_sand_ripple_mark.erase(key)
			touched[key] = true
	for key: String in _sand_ripple_mark.keys():
		if not touched.has(key):
			_sand_ripple_mark.erase(key)
	return sculpted


# VISUAL_TRUTH_500 #154 — darker, slightly raised ring where a stem was planted.
func stamp_planting_ring(wx: float, wz: float, radius: float = 0.45) -> int:
	var inner_r: float = maxf(radius * PLANTING_RING_INNER_FRAC, CELL_SIZE * 0.3)
	var outer_r: float = maxf(radius, inner_r + CELL_SIZE * 0.2)
	var r2_inner: float = inner_r * inner_r
	var r2_outer: float = outer_r * outer_r
	var center_cell: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var reach: int = int(ceil(outer_r / CELL_SIZE)) + 1
	var stamped: int = 0
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cx: int = center_cell.x + dx
			var cz: int = center_cell.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var col_center: Vector3 = cell_center(cx, 0, cz)
			var ddx: float = col_center.x - wx
			var ddz: float = col_center.z - wz
			var d2: float = ddx * ddx + ddz * ddz
			if d2 < r2_inner or d2 > r2_outer:
				continue
			var key: String = _column_key(cx, cz)
			_planting_mark_strength[key] = maxf(float(_planting_mark_strength.get(key, 0.0)), 1.0)
			if _raise_planting_ring_cell(cx, cz):
				stamped += 1
	return stamped


func _raise_planting_ring_cell(cx: int, cz: int) -> bool:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0 or top_y + 1 >= rows:
		return false
	if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
		return false
	var mat: int = get_material(cx, top_y, cz)
	if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
		return false
	var nut: float = get_nutrient(cx, top_y, cz)
	nut = minf(nut + 0.05, 1.0)
	_set_cell(cx, top_y + 1, cz, mat, nut)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	return true


# VISUAL_TRUTH_500 #155 — gravel-vac clears film/detritus along a swept lane.
func clear_vacuum_lane(from_xz: Vector2, to_xz: Vector2, half_width: float = 0.35) -> int:
	var swept: Dictionary = {}
	var delta: Vector2 = to_xz - from_xz
	var span: float = delta.length()
	var steps: int = 1
	if span > 0.04:
		steps = maxi(1, int(ceil(span / (CELL_SIZE * 0.42))))
	var hw: float = maxf(half_width, CELL_SIZE * 0.25)
	for step_i in steps + 1:
		var t: float = float(step_i) / float(steps)
		var at: Vector2 = from_xz.lerp(to_xz, t) if span > 0.04 else from_xz
		_collect_vacuum_lane_columns(at.x, at.y, hw, swept)
	for key: String in swept.keys():
		_column_bed_film[key] = 0.0
	return swept.size()


func _collect_vacuum_lane_columns(wx: float, wz: float, half_width: float,
		swept: Dictionary) -> void:
	var center_cell: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var reach: int = int(ceil(half_width / CELL_SIZE)) + 1
	var hw2: float = half_width * half_width
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cx: int = center_cell.x + dx
			var cz: int = center_cell.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var col_center: Vector3 = cell_center(cx, 0, cz)
			var ddx: float = col_center.x - wx
			var ddz: float = col_center.z - wz
			if ddx * ddx + ddz * ddz > hw2:
				continue
			if _column_top_y(cx, cz) < 0:
				continue
			swept[_column_key(cx, cz)] = true


# VISUAL_TRUTH_500 #138 — retaining gravel/wood along steep terrace step faces.
func _place_terrace_retaining(x: float, z: float, radius_cells: int,
		voxel_ok: Callable) -> int:
	var center: Vector3i = world_to_cell(Vector3(x, y_max * 0.5, z))
	var reach: int = radius_cells * 3 + 6
	var placed: int = 0
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var top_a: int = _column_top_y(cx, cz)
			if top_a < 0:
				continue
			for face: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var nx: int = cx + face.x
				var nz: int = cz + face.y
				if not _in_bounds(nx, 0, nz):
					continue
				var top_b: int = _column_top_y(nx, nz)
				if top_b < 0:
					continue
				if top_a - top_b > TERRACE_RETAIN_MIN_STEP - 1:
					placed += _stack_retaining_at_face(nx, nz, top_b, top_a, voxel_ok,
						_hash_retain_seed(cx, cz, nx, nz))
				elif top_b - top_a > TERRACE_RETAIN_MIN_STEP - 1:
					placed += _stack_retaining_at_face(cx, cz, top_a, top_b, voxel_ok,
						_hash_retain_seed(cx, cz, nx, nz))
	return placed


func _hash_retain_seed(ax: int, az: int, bx: int, bz: int) -> int:
	return absi(ax * 92821 ^ az * 68917 ^ bx * 45013 ^ bz * 27367)


func _retaining_mat_for_seed(rng_seed: int) -> int:
	# Mostly fist-sized gravel; occasional dark lava reads as driftwood chips.
	return CellMaterial.LAVA_ROCK if (rng_seed % 9) == 0 else CellMaterial.GRAVEL


func _stack_retaining_at_face(low_cx: int, low_cz: int, low_top: int, high_top: int,
		voxel_ok: Callable, rng_seed: int) -> int:
	var layers: int = clampi(high_top - low_top - 1, 1, 3)
	var retain_mat: int = _retaining_mat_for_seed(rng_seed)
	var nut: float = float(BASELINE_BY_MATERIAL.get(retain_mat, 0.05))
	var placed: int = 0
	for side in [-1, 0, 1]:
		var cx: int = low_cx + side
		if not _in_bounds(cx, 0, low_cz):
			continue
		var col_top: int = _column_top_y(cx, low_cz)
		if col_top < 0:
			continue
		if absi(col_top - low_top) > 1:
			continue
		for layer in layers:
			var ny: int = col_top + 1 + layer
			if ny < 0 or ny >= rows:
				continue
			if get_material(cx, ny, low_cz) != CellMaterial.EMPTY:
				continue
			var stack_c: Vector3 = cell_center(cx, ny, low_cz)
			if not voxel_ok.call(stack_c.x, stack_c.y, stack_c.z, CELL_SIZE * 0.12):
				continue
			_set_cell(cx, ny, low_cz, retain_mat, nut)
			_sculpt_touched_columns[_column_key(cx, low_cz)] = true
			placed += 1
	return placed


# VISUAL_TRUTH_500 #140 — lighter, lower open-sand path along one relief spline.
func carve_worn_sand_path(voxel_ok: Callable, path_seed: int,
		sand_mat: int = CellMaterial.SAND, anchor_x: float = 0.0,
		anchor_z: float = 0.0, anchor_radius_cells: int = 0) -> int:
	var sand: int = sand_mat if sand_mat > CellMaterial.EMPTY else CellMaterial.SAND
	var p0 := Vector2(anchor_x, half_d * 0.58)
	var p1 := Vector2(anchor_x + half_w * 0.32, half_d * 0.12)
	var p2 := Vector2(anchor_x - half_w * 0.26, -half_d * 0.18)
	var p3 := Vector2(anchor_x * 0.35, -half_d * 0.62)
	var rng_seed: int = absi(path_seed) if path_seed != 0 else 117
	var sway_a: float = float((rng_seed % 97) - 48) / 48.0 * half_w * 0.22
	var sway_b: float = float((rng_seed % 53) - 26) / 26.0 * half_w * 0.18
	p1.x += sway_a
	p2.x += sway_b
	var steps: int = maxi(16, int((half_w + half_d) / CELL_SIZE) * 4)
	var placed: int = 0
	var reach: int = int(ceil(WORN_PATH_HALF_WIDTH_CELLS)) + 1
	var reach_r: float = anchor_radius_cells
	if reach_r > 0.0:
		reach_r = reach_r * CELL_SIZE * 2.8
	var reach_r2: float = reach_r * reach_r
	for step_i in steps + 1:
		var t: float = float(step_i) / float(steps)
		var u: float = 1.0 - t
		var at: Vector2 = u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3
		if reach_r2 > 0.01:
			var ddx: float = at.x - anchor_x
			var ddz: float = at.y - anchor_z
			if ddx * ddx + ddz * ddz > reach_r2:
				continue
		var center: Vector3i = world_to_cell(Vector3(at.x, y_max * 0.5, at.y))
		for dx in range(-reach, reach + 1):
			for dz in range(-reach, reach + 1):
				var d2: float = float(dx * dx + dz * dz)
				if d2 > WORN_PATH_HALF_WIDTH_CELLS * WORN_PATH_HALF_WIDTH_CELLS:
					continue
				var cx: int = center.x + dx
				var cz: int = center.z + dz
				if not _in_bounds(cx, 0, cz):
					continue
				placed += _carve_worn_path_cell(cx, cz, sand, voxel_ok)
	return placed


func _carve_worn_path_cell(cx: int, cz: int, sand_mat: int, voxel_ok: Callable) -> int:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return 0
	var placed: int = 0
	var cap_mat: int = get_material(cx, top_y, cz)
	if cap_mat != CellMaterial.EMPTY and cap_mat != CellMaterial.GRAVEL and top_y > 0:
		var below: int = get_material(cx, top_y - 1, cz)
		if below != CellMaterial.EMPTY and below != CellMaterial.GRAVEL:
			clear_cell(cx, top_y, cz)
			placed += 1
			top_y = _column_top_y(cx, cz)
			if top_y < 0:
				return placed
			cap_mat = get_material(cx, top_y, cz)
	if top_y + 1 < rows and get_material(cx, top_y + 1, cz) == CellMaterial.EMPTY:
		var stack_c: Vector3 = cell_center(cx, top_y + 1, cz)
		if voxel_ok.call(stack_c.x, stack_c.y, stack_c.z, CELL_SIZE * 0.12):
			var nut: float = float(BASELINE_BY_MATERIAL.get(sand_mat, 0.10))
			_set_cell(cx, top_y + 1, cz, sand_mat, nut)
			_sculpt_touched_columns[_column_key(cx, cz)] = true
			placed += 1
	elif get_material(cx, top_y, cz) != sand_mat and cap_mat != CellMaterial.GRAVEL:
		var center: Vector3 = cell_center(cx, top_y, cz)
		if voxel_ok.call(center.x, center.y, center.z, CELL_SIZE * 0.12):
			var nut: float = float(BASELINE_BY_MATERIAL.get(sand_mat, 0.10))
			_set_cell(cx, top_y, cz, sand_mat, nut)
			_sculpt_touched_columns[_column_key(cx, cz)] = true
			placed += 1
	return placed


# VISUAL_TRUTH_500 #141 — single-cell grain pile-up hugging each glass line.
func apply_glass_grain_line(voxel_ok: Callable) -> int:
	var placed: int = 0
	for cx in cols:
		placed += _glass_grain_column(cx, 0, voxel_ok)
		placed += _glass_grain_column(cx, depths - 1, voxel_ok)
	for cz in depths:
		placed += _glass_grain_column(0, cz, voxel_ok)
		placed += _glass_grain_column(cols - 1, cz, voxel_ok)
	return placed


func _glass_grain_column(cx: int, cz: int, voxel_ok: Callable) -> int:
	if not _in_bounds(cx, 0, cz):
		return 0
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0 or top_y + 1 >= rows:
		return 0
	if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
		return 0
	var cap_mat: int = get_material(cx, top_y, cz)
	if cap_mat == CellMaterial.EMPTY or cap_mat == CellMaterial.GRAVEL:
		return 0
	var pile_mat: int = cap_mat
	if cap_mat != CellMaterial.SAND and cap_mat != CellMaterial.WHITE_SAND \
			and cap_mat != CellMaterial.GRAVEL and cap_mat != CellMaterial.CRUSHED_CORAL:
		pile_mat = CellMaterial.SAND
	var stack_c: Vector3 = cell_center(cx, top_y + 1, cz)
	if not voxel_ok.call(stack_c.x, stack_c.y, stack_c.z, CELL_SIZE * 0.12):
		return 0
	var nut: float = float(BASELINE_BY_MATERIAL.get(pile_mat, 0.10))
	_set_cell(cx, top_y + 1, cz, pile_mat, nut)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	_glass_line_wet[_column_key(cx, cz)] = 1.0
	return 1


# VISUAL_TRUTH_500 #142 — real cap/soil alternation in the front glass band.
func apply_glass_strata_band(cap_mat: int, soil_mat: int) -> int:
	var use_cap: int = cap_mat if cap_mat > CellMaterial.EMPTY else CellMaterial.SAND
	var use_soil: int = soil_mat if soil_mat > CellMaterial.EMPTY else CellMaterial.AQUASOIL
	if use_cap == use_soil:
		use_soil = CellMaterial.DARK_SOIL if use_cap != CellMaterial.DARK_SOIL else CellMaterial.AQUASOIL
	var band: int = mini(GLASS_STRATA_BAND_DEPTH, depths)
	var painted: int = 0
	for cx in cols:
		for cz in band:
			var top_y: int = _column_top_y(cx, cz)
			if top_y < 1:
				continue
			var floor_y: int = 0
			while floor_y < top_y and get_material(cx, floor_y, cz) == CellMaterial.GRAVEL:
				floor_y += 1
			if top_y <= floor_y:
				continue
			var phase: int = (cx + cz) & 1
			var cap_y: int = top_y if phase == 0 else top_y - 1
			var soil_y: int = top_y - 1 if phase == 0 else top_y
			if cap_y <= floor_y or soil_y < floor_y:
				continue
			var cap_nut: float = float(BASELINE_BY_MATERIAL.get(use_cap, 0.10))
			var soil_nut: float = float(BASELINE_BY_MATERIAL.get(use_soil, 0.30))
			if get_material(cx, cap_y, cz) != CellMaterial.GRAVEL:
				if get_material(cx, cap_y, cz) != use_cap:
					_set_cell(cx, cap_y, cz, use_cap, cap_nut)
					painted += 1
			if get_material(cx, soil_y, cz) != CellMaterial.GRAVEL:
				if get_material(cx, soil_y, cz) != use_soil:
					_set_cell(cx, soil_y, cz, use_soil, soil_nut)
					painted += 1
			_sculpt_touched_columns[_column_key(cx, cz)] = true
	return painted


# VISUAL_TRUTH_500 #143 — merge piled mulm chips into a soft corner berm.
func stamp_mulm_berm(wx: float, wz: float, chip_count: int, flow_mag: float) -> int:
	if chip_count <= MULM_BERM_MIN_CHIPS:
		return 0
	if flow_mag > MULM_BERM_LOW_FLOW_MAX:
		return 0
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var radius: int = clampi(1 + int(float(chip_count) / 4.0), 2, 4)
	var layers: int = clampi(
		1 + int(float(chip_count - MULM_BERM_MIN_CHIPS) / 3.0), 1, 3)
	var mulm_nut: float = float(BASELINE_BY_MATERIAL.get(CellMaterial.DARK_SOIL, 0.42)) * 0.82
	var placed: int = 0
	for dx in range(-radius, radius + 1):
		for dz in range(-radius, radius + 1):
			var d2: int = dx * dx + dz * dz
			if d2 > radius * radius:
				continue
			var cx: int = center.x + dx
			var cz: int = center.z + dz
			if not _in_bounds(cx, 0, cz):
				continue
			var falloff: float = 1.0 - float(d2) / float(radius * radius)
			var lift: int = clampi(int(ceil(falloff * float(layers))), 0, layers)
			if lift <= 0:
				continue
			for _layer in lift:
				if not _stack_substrate_cell(cx, cz, CellMaterial.DARK_SOIL, mulm_nut):
					break
				placed += 1
			_column_bed_film[_column_key(cx, cz)] = minf(_bed_film_at(cx, cz), 0.34)
	return placed


# VISUAL_TRUTH_500 #149 — power-law pebble scatter denser near hardscape bases.
func scatter_power_law_pebbles(hardscape_bases: Array[Vector3], rng_seed: int, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 90491
	var n: int = maxi(count, 0)
	var out: Array = []
	if n <= 0:
		return out
	var base_count: int = hardscape_bases.size()
	var alpha_m1: float = maxf(PEBBLE_POWER_LAW_ALPHA - 1.0, 0.55)
	for _attempt in n:
		var px: float = 0.0
		var pz: float = 0.0
		if base_count > 0:
			var base: Vector3 = hardscape_bases[rng.randi() % base_count]
			var ang: float = rng.randf() * TAU
			var dist: float = rng.randf() * PEBBLE_NEAR_BASE_CELLS * CELL_SIZE
			px = base.x + cos(ang) * dist
			pz = base.z + sin(ang) * dist
		else:
			px = rng.randf_range(-half_w * 0.86, half_w * 0.86)
			pz = rng.randf_range(-half_d * 0.86, half_d * 0.86)
		px = clampf(px, -half_w + CELL_SIZE, half_w - CELL_SIZE)
		pz = clampf(pz, -half_d + CELL_SIZE, half_d - CELL_SIZE)
		# Front-glass bias matches reference pebble scatters.
		if pz > 0.0:
			pz = lerpf(pz, -absf(pz), 0.38)
		var rank: float = clampf(rng.randf(), 0.0005, 1.0)
		var sz: float = clampf(
			PEBBLE_SIZE_MIN * pow(rank, -1.0 / alpha_m1),
			PEBBLE_SIZE_MIN, PEBBLE_SIZE_MAX)
		var use_mat: int = CellMaterial.GRAVEL
		if sz >= PEBBLE_SIZE_MAX * 0.72:
			use_mat = CellMaterial.LAVA_ROCK
		var stamped: bool = _stamp_pebble_cap_cell(px, pz, use_mat)
		out.append({
			"position": Vector3(px, surface_y_at(px, pz), pz),
			"size": sz,
			"material": use_mat,
			"cell_stamped": stamped,
		})
	return out


func _stamp_pebble_cap_cell(wx: float, wz: float, mat: int) -> bool:
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var cx: int = clampi(center.x, 0, cols - 1)
	var cz: int = clampi(center.z, 0, depths - 1)
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0 or top_y + 1 >= rows:
		return false
	if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
		return false
	var cap_mat: int = get_material(cx, top_y, cz)
	if cap_mat == CellMaterial.EMPTY or cap_mat == CellMaterial.GRAVEL:
		return false
	var nut: float = float(BASELINE_BY_MATERIAL.get(mat, 0.05))
	return _stack_substrate_cell(cx, cz, mat, nut)


# VISUAL_TRUTH_500 #163 — carve dark soil tunnel mouths on the front glass.
func stamp_tunnel_doors(door_count: int, rng_seed: int) -> int:
	var want: int = clampi(door_count, 1, TUNNEL_DOOR_MAX)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 61021
	var candidates: Array[int] = []
	for cx in range(2, cols - 2):
		if _column_top_y(cx, 0) >= 3:
			candidates.append(cx)
	if candidates.is_empty():
		return 0
	var carved: int = 0
	var tries: int = 0
	while carved < want and tries < candidates.size() * 3:
		tries += 1
		var pick_i: int = rng.randi() % candidates.size()
		var cx: int = candidates[pick_i]
		candidates.remove_at(pick_i)
		if _carve_tunnel_door_at(cx):
			carved += 1
	return carved


func _carve_tunnel_door_at(cx: int) -> bool:
	var cz: int = 0
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 2:
		return false
	var cap: int = get_material(cx, top_y, cz)
	if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
		return false
	var tunnel_nut: float = float(BASELINE_BY_MATERIAL.get(CellMaterial.DARK_SOIL, 0.42))
	for cy in range(maxi(1, top_y - 2), top_y + 1):
		if get_material(cx, cy, cz) == CellMaterial.GRAVEL:
			continue
		_set_cell(cx, cy, cz, CellMaterial.DARK_SOIL, tunnel_nut)
	clear_cell(cx, top_y, cz)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	return true


# VISUAL_TRUTH_500 #164 — tiny 1-cell cone piles along the front glass.
func stamp_snail_cones(cone_count: int, rng_seed: int) -> int:
	var n: int = maxi(cone_count, 0)
	if n <= 0:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 31811
	var band: int = mini(SNAIL_CONE_GLASS_BAND, depths)
	var placed: int = 0
	for _i in n:
		var cx: int = rng.randi_range(1, maxi(1, cols - 2))
		var cz: int = rng.randi_range(0, maxi(0, band - 1))
		if _stamp_snail_cone_cell(cx, cz):
			placed += 1
	return placed


func _stamp_snail_cone_cell(cx: int, cz: int) -> bool:
	if not _in_bounds(cx, 0, cz):
		return false
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0 or top_y + 1 >= rows:
		return false
	if get_material(cx, top_y + 1, cz) != CellMaterial.EMPTY:
		return false
	var cap_mat: int = get_material(cx, top_y, cz)
	if cap_mat == CellMaterial.EMPTY or cap_mat == CellMaterial.GRAVEL:
		return false
	var nut: float = get_nutrient(cx, top_y, cz)
	if not _stack_substrate_cell(cx, cz, cap_mat, nut):
		return false
	_column_bed_film[_column_key(cx, cz)] = minf(_bed_film_at(cx, cz), 0.62)
	return true


# VISUAL_TRUTH_500 #146 — biofilm pad footprint with nibbled corners (seeded).
func substrate_film_pad_offsets(pad_seed: int) -> Array[Vector2i]:
	var h: int = absi(pad_seed * 1103515245 + 12345)
	var out: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if dx == 0 and dz == 0:
				out.append(Vector2i(dx, dz))
				continue
			var is_corner: bool = absi(dx) == 1 and absi(dz) == 1
			if is_corner:
				var corner_idx: int = (2 + dx) * 3 + (2 + dz)
				if ((h >> (corner_idx % 12)) & 1) == 0:
					continue
			elif ((h >> 8) & 3) == 0 and (dx + dz + h) % 5 == 0:
				continue
			out.append(Vector2i(dx, dz))
	return out


func spawn_substrate_film_voxel(wx: float, wz: float, pad_seed: int = -1) -> Dictionary:
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	if pad_seed < 0:
		pad_seed = absi(int(wx * 374.0) ^ int(wz * 521.0) ^ center.x * 22121 ^ center.z * 18041)
	var offsets: Array[Vector2i] = substrate_film_pad_offsets(pad_seed)
	var stamped: int = 0
	for off: Vector2i in offsets:
		var cx: int = center.x + off.x
		var cz: int = center.z + off.y
		if not _in_bounds(cx, 0, cz):
			continue
		if _column_top_y(cx, cz) < 0:
			continue
		var film_val: float = 0.42 + float((pad_seed ^ cx * 13 ^ cz * 17) % 9) / 90.0
		_column_bed_film[_column_key(cx, cz)] = minf(_bed_film_at(cx, cz), film_val)
		stamped += 1
	var pad_span: float = CELL_SIZE * 0.72
	return {
		"seed": pad_seed,
		"cells": stamped,
		"size_xz": pad_span,
		"offsets": offsets,
	}


# VISUAL_TRUTH_500 #137 — clean foreground sand wedge kept plant-free.
func mark_open_sand_foreground(wedge_depth_frac: float = OPEN_SAND_WEDGE_DEFAULT_FRAC) -> int:
	var frac: float = clampf(wedge_depth_frac, 0.08, 0.55)
	_open_sand_wedge_frac = frac
	var band: int = maxi(1, int(round(float(depths) * frac)))
	var center_cx: float = float(cols - 1) * 0.5
	var painted: int = 0
	for cz in band:
		var depth_t: float = float(cz) / maxf(1.0, float(band - 1)) if band > 1 else 0.0
		var half_span: float = lerpf(float(cols) * 0.52, float(cols) * 0.24, depth_t)
		for cx in cols:
			if absf(float(cx) - center_cx) > half_span:
				continue
			var key: String = _column_key(cx, cz)
			_open_sand_foreground[key] = true
			_planting_mark_strength.erase(key)
			if _paint_open_sand_cap(cx, cz):
				painted += 1
	return painted


func is_open_sand_foreground_cell(cx: int, cz: int) -> bool:
	if not _in_bounds(cx, 0, cz):
		return false
	if _open_sand_foreground.has(_column_key(cx, cz)):
		return true
	if _open_sand_wedge_frac < 0.0:
		return false
	var band: int = maxi(1, int(round(float(depths) * _open_sand_wedge_frac)))
	if cz >= band:
		return false
	var center_cx: float = float(cols - 1) * 0.5
	var depth_t: float = float(cz) / maxf(1.0, float(band - 1)) if band > 1 else 0.0
	var half_span: float = lerpf(float(cols) * 0.52, float(cols) * 0.24, depth_t)
	return absf(float(cx) - center_cx) <= half_span


func _paint_open_sand_cap(cx: int, cz: int) -> bool:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return false
	var cap: int = get_material(cx, top_y, cz)
	if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
		return false
	var sand_mat: int = CellMaterial.SAND
	if _is_sand_cap_mat(cap):
		sand_mat = cap
	var nut: float = float(BASELINE_BY_MATERIAL.get(sand_mat, 0.10))
	if get_material(cx, top_y, cz) == sand_mat:
		return false
	_set_cell(cx, top_y, cz, sand_mat, nut)
	_sculpt_touched_columns[_column_key(cx, cz)] = true
	return true


# VISUAL_TRUTH_500 #144 — catappa/oak leaf litter flake scatter specs.
func scatter_leaf_litter(rng_seed: int, count: int, blackwater: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var n: int = maxi(count, 0)
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 44017
	var brown_lo: float = 0.58 if blackwater else 0.38
	var brown_hi: float = 0.94 if blackwater else 0.76
	var curl_lo: float = 0.42 if blackwater else 0.16
	var curl_hi: float = 0.78 if blackwater else 0.48
	for _i in n:
		var px: float = rng.randf_range(-half_w * 0.82, half_w * 0.82)
		var pz: float = rng.randf_range(-half_d * 0.82, half_d * 0.42)
		if not blackwater and rng.randf() < 0.28:
			pz = rng.randf_range(-half_d * 0.35, half_d * 0.55)
		px = clampf(px, -half_w + CELL_SIZE, half_w - CELL_SIZE)
		pz = clampf(pz, -half_d + CELL_SIZE, half_d - CELL_SIZE)
		var sy: float = surface_y_at(px, pz)
		if sy <= y_origin + CELL_SIZE * 0.15:
			continue
		var brown_t: float = lerpf(brown_lo, brown_hi, rng.randf())
		var curl_lift: float = lerpf(curl_lo, curl_hi, rng.randf())
		curl_lift *= CELL_SIZE * 0.5
		out.append({
			"position": Vector3(px, sy + CELL_SIZE * 0.04, pz),
			"curl_lift": curl_lift,
			"brown_t": brown_t,
		})
	return out


# VISUAL_TRUTH_500 #147 — deep soil gas escape tilts one cap grain half a cell.
func trigger_bed_gas_burp(wx: float, wz: float) -> Dictionary:
	var top: Vector3i = column_top_cell(wx, wz)
	if top.x < 0:
		return {"fired": false}
	var cx: int = top.x
	var cz: int = top.z
	if _column_soil_depth(cx, cz) < BED_GAS_BURP_MIN_SOIL_DEPTH:
		return {"fired": false, "cx": cx, "cz": cz}
	var cap: int = get_material(cx, top.y, cz)
	if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
		return {"fired": false, "cx": cx, "cz": cz}
	var hash_i: int = absi(int(wx * 317.0) ^ int(wz * 523.0) ^ cx * 131 ^ cz * 97)
	var sign_f: float = -1.0 if (hash_i & 1) == 0 else 1.0
	var tilt_y: float = BED_GAS_BURP_HALF_CELL * sign_f
	var key: String = _column_key(cx, cz)
	_cap_grain_tilt[key] = tilt_y
	if sign_f < 0.0 and top.y > 0 and cap != CellMaterial.GRAVEL:
		if get_material(cx, top.y - 1, cz) == CellMaterial.EMPTY:
			var nut: float = get_nutrient(cx, top.y, cz)
			_set_cell(cx, top.y - 1, cz, cap, nut)
			clear_cell(cx, top.y, cz)
	elif sign_f > 0.0:
		var nut_up: float = get_nutrient(cx, top.y, cz)
		_stack_substrate_cell(cx, cz, cap, nut_up)
	var col_c: Vector3 = cell_center(cx, top.y, cz)
	return {
		"fired": true,
		"wx": wx,
		"wz": wz,
		"cx": cx,
		"cz": cz,
		"tilt_y": tilt_y,
		"linger_days": BED_GAS_BURP_LINGER_DAYS,
		"surface_y": surface_y_at(col_c.x, col_c.z),
	}


func _column_soil_depth(cx: int, cz: int) -> int:
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 0:
		return 0
	var soil_cells: int = 0
	for cy in range(top_y, -1, -1):
		var mat: int = get_material(cx, cy, cz)
		if mat == CellMaterial.EMPTY or mat == CellMaterial.GRAVEL:
			break
		if cy == top_y and _is_sand_cap_mat(mat):
			continue
		soil_cells += 1
	return soil_cells


func _tick_cap_grain_tilt_fade(sim_day_dt: float) -> void:
	if sim_day_dt <= 0.0 or _cap_grain_tilt.is_empty():
		return
	var fade: float = sim_day_dt / maxf(BED_GAS_BURP_LINGER_DAYS, 0.001)
	var stale: Array[String] = []
	for key: String in _cap_grain_tilt.keys():
		var next: float = float(_cap_grain_tilt[key])
		if next > 0.0:
			next = maxf(0.0, next - BED_GAS_BURP_HALF_CELL * fade)
		else:
			next = minf(0.0, next + BED_GAS_BURP_HALF_CELL * fade)
		if absf(next) <= 0.02:
			stale.append(key)
		else:
			_cap_grain_tilt[key] = next
	for key in stale:
		_cap_grain_tilt.erase(key)


# VISUAL_TRUTH_500 #156 — fert tab disc pressed at the front glass face.
func place_root_tab_at_glass(wx: float, wz: float) -> Dictionary:
	var cx: int = clampi(world_to_cell(Vector3(wx, y_max * 0.5, wz)).x, 0, maxi(0, cols - 1))
	var cz: int = 0
	var col_x: float = cell_center(cx, 0, cz).x
	var glass_z: float = cell_center(cx, 0, cz).z - CELL_SIZE * 0.46
	var sy: float = surface_y_at(col_x, cell_center(cx, 0, cz).z)
	var pressed: bool = false
	var top_y: int = _column_top_y(cx, cz)
	if top_y >= 0:
		var cap: int = get_material(cx, top_y, cz)
		if cap != CellMaterial.EMPTY and cap != CellMaterial.GRAVEL:
			_planting_mark_strength[_column_key(cx, cz)] = 0.72
			pressed = true
	return {
		"position": Vector3(col_x, sy + CELL_SIZE * 0.03, glass_z),
		"disc_radius": ROOT_TAB_DISC_RADIUS,
		"dissolve_s": ROOT_TAB_GLASS_DISSOLVE_S,
		"pressed": pressed,
		"cx": cx,
		"cz": cz,
	}


# VISUAL_TRUTH_500 #167 — aged waste sinks half a cell into grain gaps.
func sink_aged_waste_cell(wx: float, wz: float, age_days: float) -> float:
	if age_days <= 0.0:
		return 0.0
	var top: Vector3i = column_top_cell(wx, wz)
	if top.x < 0:
		return 0.0
	var cap: int = get_material(top.x, top.y, top.z)
	if cap == CellMaterial.EMPTY or cap == CellMaterial.GRAVEL:
		return 0.0
	if age_days < AGED_WASTE_SINK_THRESHOLD_DAYS:
		var t: float = clampf(age_days / AGED_WASTE_SINK_THRESHOLD_DAYS, 0.0, 1.0)
		t = t * t
		return AGED_WASTE_SINK_DEPTH * t
	return AGED_WASTE_SINK_DEPTH


# VISUAL_TRUTH_500 #173 — dark oval burrow mouths at driftwood bases.
func stamp_burrow_doors(wood_bases: Array[Vector3], rng_seed: int) -> int:
	if wood_bases.is_empty():
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(rng_seed) if rng_seed != 0 else 75203
	var want: int = clampi(1 + (rng.randi() % 2), 1, BURROW_DOOR_MAX)
	want = mini(want, wood_bases.size())
	var carved: int = 0
	var pool: Array[Vector3] = wood_bases.duplicate()
	while carved < want and not pool.is_empty():
		var pick: int = rng.randi() % pool.size()
		var base: Vector3 = pool[pick]
		pool.remove_at(pick)
		if _stamp_burrow_door_at(base.x, base.z):
			carved += 1
	return carved


func _stamp_burrow_door_at(wx: float, wz: float) -> bool:
	var center: Vector3i = world_to_cell(Vector3(wx, y_max * 0.5, wz))
	var cx: int = clampi(center.x, 0, cols - 1)
	var cz: int = clampi(center.z, 0, depths - 1)
	var top_y: int = _column_top_y(cx, cz)
	if top_y < 1:
		return false
	var opened: bool = false
	var door_nut: float = float(BASELINE_BY_MATERIAL.get(CellMaterial.DARK_SOIL, 0.42))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var oval: int = dx * dx + dz * dz
			if oval > 2:
				continue
			var tx: int = cx + dx
			var tz: int = cz + dz
			if not _in_bounds(tx, 0, tz):
				continue
			var col_top: int = _column_top_y(tx, tz)
			if col_top < 0:
				continue
			if dx == 0 and dz == 0:
				var mouth: int = get_material(tx, col_top, tz)
				if mouth != CellMaterial.EMPTY and mouth != CellMaterial.GRAVEL:
					clear_cell(tx, col_top, tz)
					opened = true
			elif oval <= 1:
				if get_material(tx, col_top, tz) != CellMaterial.GRAVEL:
					_set_cell(tx, col_top, tz, CellMaterial.DARK_SOIL, door_nut)
			_sculpt_touched_columns[_column_key(tx, tz)] = true
	if opened:
		return true
	return false
