extends SceneTree

# The scape has to use the water VOLUME (VISUAL_DIRECTIONS #17).
#
# `aquascape_craft.analyze_scape()` already scores composition — and scores it
# well — but it scores the grid the PLAYER built, in the editor, and it scores
# it in XZ. The tank that actually boots is assembled by procedural layouts in
# world.gd, nothing checks the result, and neither says anything about height.
#
# The gap shows up twice in the capture set: the hero angles carry no highlight
# because nothing reaches the upper third of the water to catch the lamp, and
# the close angle is undifferentiated mid-water. Both are the same fact.

const SC = preload("res://scripts/scape_composition.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_scape_composition")

	# --- Mass spreads across the bands an item SPANS ---
	# A blade running floor to surface belongs to all three bands. Counting it
	# only where its root sits is how a tank full of tall stems measures empty
	# on top — which is exactly the mistake this replaces.
	var tall: Array = [SC.item(0.0, 6.0, 1.0)]
	var occ: PackedFloat32Array = SC.band_occupancy(tall, 0.0, 6.0)
	t.equals(occ.size(), SC.BANDS, "three bands")
	for i in occ.size():
		t.approx(occ[i], 1.0 / 3.0, "a full-height stem fills every band", 0.001)

	# A carpet sits only in the bottom band.
	var carpet: PackedFloat32Array = SC.band_occupancy(
		[SC.item(0.0, 0.3, 1.0)], 0.0, 6.0)
	t.approx(carpet[0], 1.0, "a carpet is entirely bottom band", 0.001)
	t.approx(carpet[2], 0.0, "…and nothing is on top", 0.001)

	# A zero-height item lands in the band its surface is in.
	var flat_rock: PackedFloat32Array = SC.band_occupancy(
		[SC.item(4.5, 4.5, 1.0)], 0.0, 6.0)
	t.approx(flat_rock[2], 1.0, "a flat item sits in one band", 0.001)

	# --- Occupancy is a distribution ---
	var mixed: Array = [
		SC.item(0.0, 1.0, 3.0), SC.item(0.0, 6.0, 1.0), SC.item(2.0, 4.0, 2.0),
	]
	var mocc: PackedFloat32Array = SC.band_occupancy(mixed, 0.0, 6.0)
	var total: float = 0.0
	for v in mocc:
		total += v
		t.in_range(v, 0.0, 1.0, "each band is a fraction")
	t.approx(total, 1.0, "bands sum to 1", 0.001)

	# --- The failure this exists to catch ---
	# Everything on the floor: the grade must call out the empty upper band.
	var bottom_heavy: Array = []
	for i in 12:
		bottom_heavy.append(SC.item(0.0, 0.8, 1.0, -3.0 + float(i) * 0.5))
	var bh: PackedFloat32Array = SC.band_occupancy(bottom_heavy, 0.0, 6.0)
	var bh_grade: Array[Dictionary] = SC.grade(bh, SC.focal_offset_frac(bottom_heavy, 6.0))
	var named: Dictionary = {}
	for row in bh_grade:
		named[String(row["name"])] = row
	t.check(not bool((named["upper band"] as Dictionary)["ok"]),
		"a floor-only scape must fail the upper band")
	t.check(not bool((named["mid band"] as Dictionary)["ok"]),
		"…and the mid band")
	t.approx(SC.open_band_fraction(bh), 2.0 / 3.0,
		"two of three bands are open", 0.01)

	# --- …and the opposite failure ---
	# A column filled evenly top to bottom is a hedge, not a scape.
	var hedge: PackedFloat32Array = SC.band_occupancy(
		[SC.item(0.0, 6.0, 1.0, 2.0)], 0.0, 6.0)
	var hedge_named: Dictionary = {}
	for row in SC.grade(hedge, 0.3):
		hedge_named[String(row["name"])] = row
	t.check(not bool((hedge_named["top vs bottom"] as Dictionary)["ok"]),
		"an evenly-filled column must fail top-vs-bottom — that is a hedge, "
			+ "and it leaves no swimming room")

	# --- A composed scape passes all four ---
	# Masses matter as much as heights. A single light stem cannot hold the
	# upper third against fifteen units of floor mass — which is precisely why
	# a tank can be "full of tall plants" and still measure empty on top.
	var good: Array = [
		SC.item(0.0, 0.6, 5.0, -2.2),   # foreground carpet, opposite the focal
		SC.item(0.0, 2.4, 4.0, 1.6),    # midground bush
		SC.item(0.0, 5.4, 9.0, 2.4),    # background STAND, reaching the surface
		SC.item(0.2, 1.8, 5.0, 2.0),    # focal stone
	]
	var gocc: PackedFloat32Array = SC.band_occupancy(good, 0.0, 6.0)
	var gfocal: float = SC.focal_offset_frac(good, 6.0)
	for row in SC.grade(gocc, gfocal):
		t.check(bool(row["ok"]),
			"a composed scape should pass %s (got %.3f, want %s)"
				% [row["name"], float(row["value"]), row["want"]])

	# --- Focal offset ---
	t.approx(SC.focal_offset_frac([SC.item(0, 1, 1, 0.0)], 6.0), 0.0,
		"mass at the centre reads 0", 0.001)
	t.approx(SC.focal_offset_frac([SC.item(0, 1, 1, 3.0)], 6.0), 0.5,
		"halfway out reads 0.5", 0.001)
	t.approx(SC.focal_offset_frac([SC.item(0, 1, 1, -3.0)], 6.0), -0.5,
		"…and is signed", 0.001)
	# Mass-weighted, not a plain mean: a boulder outweighs a sprig.
	var weighted: float = SC.focal_offset_frac(
		[SC.item(0, 1, 9.0, 3.0), SC.item(0, 1, 1.0, -3.0)], 6.0)
	t.check(weighted > 0.3, "the heavier side wins (got %.2f)" % weighted)
	var centred_grade: Array[Dictionary] = SC.grade(
		SC.band_occupancy(good, 0.0, 6.0), 0.02)
	for row in centred_grade:
		if String(row["name"]) == "focal offset":
			t.check(not bool(row["ok"]),
				"dead centre must fail — it is the one placement every "
					+ "aquascaping tradition agrees is wrong")

	# Dense-jungle intent relaxes focal offset (HOLISTIC #021 / #019).
	var jungle_expect: Dictionary = SC.expect_for_intent("dense_jungle")
	t.check(float(jungle_expect.get("focal_offset_min", 1.0)) < SC.FOCAL_OFFSET_MIN,
		"dense jungles accept a softer focal offset than the universal rule")
	var jungle_grade: Array[Dictionary] = SC.grade(
		SC.band_occupancy(good, 0.0, 6.0), 0.035, jungle_expect)
	for row in jungle_grade:
		if String(row["name"]) == "focal offset":
			t.check(bool(row["ok"]),
				"a mild jungle offset passes under dense_jungle expectations")

	# Stone-garden / Iwagumi: carpet + low stones must not require mid/upper fill.
	var stone_expect: Dictionary = SC.expect_for_intent("stone_garden")
	t.approx(float(stone_expect.get("upper_band_min", 1.0)), 0.0,
		"stone_garden allows empty upper band", 0.001)
	t.approx(float(stone_expect.get("mid_band_min", 1.0)), 0.0,
		"stone_garden allows empty mid band", 0.001)
	var carpet_only: Array = [SC.item(0.0, 0.2, 4.0, 0.5)]
	var stone_grade: Array[Dictionary] = SC.grade(
		SC.band_occupancy(carpet_only, 0.0, 6.0), 0.0, stone_expect)
	for row in stone_grade:
		if String(row["name"]) in ["upper band", "mid band", "focal offset"]:
			t.check(bool(row["ok"]),
				"stone_garden carpet-only passes %s" % String(row["name"]))

	# --- The bias leans a layout, it does not relocate it ---
	# smoke_scenario_layouts caught the unbounded version: a `corner_refuge`
	# stem at x = -5.85 with a 0.7 pull toward +3.0 landed at +2.6, out of the
	# corner the layout exists to make.
	var moved: float = SC.bias_toward(-5.85, 3.0, 0.7)
	t.check(absf(moved - (-5.85)) <= SC.FOCAL_MAX_SHIFT + 0.001,
		"a corner plant moves at most FOCAL_MAX_SHIFT (went to %.2f)" % moved)
	t.check(moved < 0.0, "…and stays on its own side of the tank")
	t.approx(SC.bias_toward(0.2, 3.0, 0.05), 0.34,
		"a small pull is not capped", 0.01)
	t.approx(SC.bias_toward(1.0, 3.0, 0.0), 1.0, "zero pull moves nothing", 0.001)
	t.check(absf(SC.bias_toward(9.0, -3.0, 1.0) - 9.0) <= SC.FOCAL_MAX_SHIFT + 0.001,
		"the cap is symmetric")

	# --- Degenerate inputs ---
	t.equals(SC.band_occupancy([], 0.0, 6.0).size(), SC.BANDS,
		"an empty scape still returns bands")
	t.approx(SC.band_occupancy([SC.item(0, 1, 1)], 5.0, 5.0)[0], 0.0,
		"a zero-height column does not divide by zero", 0.001)
	t.approx(SC.focal_offset_frac([], 6.0), 0.0, "no items, no offset", 0.001)
	t.approx(SC.focal_offset_frac([SC.item(0, 1, 1, 3.0)], 0.0), 0.0,
		"a zero half-width does not divide by zero", 0.001)
	t.approx(SC.band_occupancy([SC.item(0, 1, 0.0)], 0.0, 6.0)[0], 0.0,
		"massless items contribute nothing", 0.001)
	t.check(SC.format_report(SC.band_occupancy(good, 0.0, 6.0), gfocal).length() > 0,
		"the report formats")

	# --- Swim corridor (HOLISTIC #030) ---
	# Dense planting with a clear mid-water passage must pass; a solid hedge
	# of blocking mass across the tank must fail. Measurement only — nothing
	# deletes plants to satisfy the score.
	var corridor_ok_items: Array = [
		SC.item(0.0, 5.0, 8.0, -3.5, 0.0, 0.9),  # left wall
		SC.item(0.0, 5.0, 8.0, 3.5, 0.0, 0.9),   # right wall
		SC.item(0.0, 1.0, 2.0, 0.0, 2.5, 0.4),   # back carpet — leaves mid open
	]
	var c_ok: Dictionary = SC.swim_corridor(corridor_ok_items, 6.0, 4.0, 0.0, 6.0)
	t.check(float(c_ok["corridor_frac"]) >= SC.CORRIDOR_MIN,
		"a mid-water passage scores a corridor (got %.2f)" % float(c_ok["corridor_frac"]))
	var corridor_block: Array = []
	for i in 14:
		for j in 10:
			corridor_block.append(SC.item(0.0, 5.0, 8.0,
				-6.0 + float(i) * 0.9, -4.0 + float(j) * 0.9, 0.55))
	var c_bad: Dictionary = SC.swim_corridor(corridor_block, 6.0, 4.0, 0.0, 6.0)
	t.check(float(c_bad["corridor_frac"]) < SC.CORRIDOR_MIN,
		"a solid hedge fails the corridor (got %.2f)" % float(c_bad["corridor_frac"]))
	var c_empty: Dictionary = SC.swim_corridor([], 6.0, 4.0, 0.0, 6.0)
	t.approx(float(c_empty["corridor_frac"]), 1.0, "an empty tank is fully open", 0.01)
	var named_c: Dictionary = {}
	for row in SC.grade(SC.band_occupancy(corridor_ok_items, 0.0, 6.0),
			SC.focal_offset_frac(corridor_ok_items, 6.0), {}, c_ok):
		named_c[String(row["name"])] = row
	t.check(named_c.has("swim corridor"), "grade includes the corridor row when supplied")
	t.check(bool((named_c["swim corridor"] as Dictionary)["ok"]),
		"dense-with-passage passes the corridor grade")

	# --- Items outside the column are clamped, not dropped ---
	var overshoot: PackedFloat32Array = SC.band_occupancy(
		[SC.item(-2.0, 9.0, 1.0)], 0.0, 6.0)
	var os_total: float = 0.0
	for v in overshoot:
		os_total += v
	t.approx(os_total, 1.0, "an item taller than the tank still sums to 1", 0.01)

	# A weathered outcrop is anchored on the local bed. Tiny inclusions and
	# ledges stay in contact, even when the strata tilt in all three axes.
	var axes := Basis.from_euler(Vector3(0.17, -0.42, 0.28))
	var base := Transform3D(axes * Basis.from_scale(Vector3(0.62, 0.34, 0.5)), Vector3.ZERO)
	var supports: Array[Transform3D] = []
	base.origin = SC.seat_stone_cell(base, supports, 2.4, -0.08)
	var low := INF
	for corner in 8:
		var vertex := AABB(-Vector3.ONE, Vector3.ONE * 2.0).get_endpoint(corner)
		low = minf(low, (base * vertex).y)
	t.approx(low, 2.32, "lowest rotated corner is buried by the chosen amount", 0.001)
	supports.append(base)
	var chip := Transform3D(Basis.from_scale(Vector3(0.04, 0.02, 0.03)),
		base * Vector3(4.0, 0.2, 0.0))
	var seated := SC.seat_stone_cell(chip, supports, 2.4, -0.08)
	var contact := base * Vector3(1.0, 0.2, 0.0)
	var inside := (chip.basis.inverse() * (contact - seated)).abs()
	t.check(inside[inside.max_axis_index()] < 1.0, "vein shares material with the tilted rock")
	t.check((base.affine_inverse() * seated).x > 1.0, "vein is still visible above the face")
	chip.origin = contact
	t.equals(SC.seat_stone_cell(chip, supports, 2.4, -0.08), contact,
		"an attached chip retains its authored placement")

	_check_stands(t)
	quit(t.finish())


class SlopedBed extends TerrainVoxelGrid:
	func surface_y_at(x: float, z: float) -> float:
		return 1.7 + x * 0.16 + z * 0.04


func _check_stands(t: TestSupport.Suite) -> void:
	# Use the live planter without starting a full World build.
	var world: Node3D = load("res://scripts/world.gd").new()
	var plants := Node3D.new()
	root.add_child(plants)
	var sim := SimDriver.new()
	world.set("plants_root", plants)
	world.set("sim", sim)
	world.set("terrain_grid", SlopedBed.new())
	world.set("_focal_side_cache", 1)
	var rng: RandomNumberGenerator = world.get("_rng")
	rng.seed = 923
	var spec := {"leaf_form": "lance", "leaf_length": 3, "max": [11, 18],
		"rate": 0.18, "sway": 0.16, "reaches_surface": true,
		"ramp": [Color.DARK_GREEN, Color.GREEN, Color.YELLOW_GREEN,
			Color.OLIVE, Color.CORAL, Color.RED]}
	var center := Vector2(SC.power_point_x(8.0, 1) - 0.95, -1.0)
	world.call("_spawn_stand", spec, center, 9, 0.6, 2, 4)
	center.x = SC.bias_toward(center.x, SC.power_point_x(8.0, 1), SC.focal_pull_for_height(18))
	t.check(plants.get_child_count() >= 4, "an unobstructed bunch keeps its crown and flanks")
	var leaned := 0
	for plant: Plant in plants.get_children():
		var pos := plant.global_position
		var delta := Vector2(pos.x, pos.z) - center
		t.check(delta.length() <= 0.601, "shortened edge shoots stay with their stand")
		t.approx(pos.y, world.call("column_surface_y", pos.x, pos.z),
			"crown rests on the shifted terrain column", 0.001)
		if plant.lean_gain > 1.0:
			leaned += 1
			t.check(plant.lean_override.dot(delta.normalized()) > 0.99,
				"trimmed shoots fan out from the actual center")
	t.check(leaned >= 2, "dome has at least two outward shoots")
	sim.free()
	plants.free()
	world.free()
