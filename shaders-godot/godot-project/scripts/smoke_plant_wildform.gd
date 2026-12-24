extends SceneTree

# PA-A06 / NATURALISM #40 — habit silhouette / wildform diversity gate.
#
# Fixed-seed stem / rosette / rhizome / carpet / ribbon plants must land on
# pairwise-distinct voxel silhouettes after a shared growth budget. A second
# pass grows a cohort of mutated genomes under a pinned RNG and asserts the
# median pairwise distance stays above a (softer) stamp-detect floor.
#
# Uses PlantAccuracyTestStub (swarm I04) for occupancy / distance / exemplars.

const Stub := preload("res://scripts/plant_accuracy_test_stub.gd")

const GROW_STEPS: int = 18
const INITIAL_HEIGHT: int = 3
const WILD_COHORT: int = 50
const FIXED_RNG_SEED: int = 20261212

# Mission names → stub HABIT_EXEMPLARS keys.
const HABIT_KEYS: Array[String] = [
	"stem", "rosette", "rhizome_epiphyte", "carpet", "ribbon",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_wildform")
	seed(FIXED_RNG_SEED)

	var host := Node3D.new()
	host.name = "WildformHost"
	root.add_child(host)

	var habit_tau: float = Stub.HABIT_DISTANCE_FLOOR
	var wild_tau: float = Stub.WILDFORM_DISTANCE_FLOOR
	var occ_by_habit: Dictionary = {}

	for habit in HABIT_KEYS:
		var params: Dictionary = _habit_params(habit)
		t.check(not params.is_empty(), "habit_exemplar(%s) known" % habit)
		var plant_seed: int = FIXED_RNG_SEED ^ int(params.get("asymmetry_seed", 0))
		seed(plant_seed)
		var plant: Plant = Stub.make_plant(host, params, INITIAL_HEIGHT)
		Stub.grow_steps(plant, GROW_STEPS)
		var occ: Dictionary = Stub.voxel_occupancy(plant)
		t.check(not occ.is_empty(),
			"%s occupancy non-empty after growth (%d cells)" % [habit, occ.size()])
		_assert_habit_gate(t, habit, plant)
		occ_by_habit[habit] = occ

		# Determinism: same seed + same asymmetry → identical occupancy.
		seed(plant_seed)
		var twin: Plant = Stub.make_plant(host, params, INITIAL_HEIGHT)
		Stub.grow_steps(twin, GROW_STEPS)
		var twin_occ: Dictionary = Stub.voxel_occupancy(twin)
		t.approx(Stub.silhouette_distance(occ, twin_occ), 0.0,
			"%s same-seed silhouette is deterministic" % habit, 0.001)
		twin.free()
		plant.free()

	# Pairwise habit separation (PA-A06 acceptance).
	for i in HABIT_KEYS.size():
		for j in range(i + 1, HABIT_KEYS.size()):
			var a: String = HABIT_KEYS[i]
			var b: String = HABIT_KEYS[j]
			var dist: float = Stub.silhouette_distance(
				occ_by_habit[a], occ_by_habit[b])
			t.check(dist > habit_tau,
				"habit %s vs %s distance %.3f > %.2f"
					% [a, b, dist, habit_tau])

	# Wildform cohort (#40): mutated genomes under fixed seed must not stamp.
	var wild_occ: Array = []
	for n in WILD_COHORT:
		var base: Dictionary = _habit_params(HABIT_KEYS[n % HABIT_KEYS.size()])
		base["asymmetry_seed"] = 50000 + n * 917
		seed(FIXED_RNG_SEED + 7 + n)
		var kid: Dictionary = PlantGenome.duplicate_mutate(base, 1)
		# Preserve the habit gates mutate may jitter away from.
		kid["is_carpet"] = bool(base.get("is_carpet", false))
		kid["is_epiphyte"] = bool(base.get("is_epiphyte", false))
		kid["leaf_form"] = String(base.get("leaf_form", kid.get("leaf_form", "spade")))
		if base.has("whorled_leaves"):
			kid["whorled_leaves"] = bool(base.get("whorled_leaves", false))
		if base.has("whorl_count"):
			kid["whorl_count"] = int(base.get("whorl_count", 3))
		kid["asymmetry_seed"] = int(base["asymmetry_seed"])
		kid["melt_susceptibility"] = 0.0
		# Do not force non-canonical growth_habit strings; let enrich derive.
		kid.erase("growth_habit")
		seed(FIXED_RNG_SEED + 7000 + n)
		var wp: Plant = Stub.make_plant(host, kid, INITIAL_HEIGHT)
		Stub.grow_steps(wp, GROW_STEPS)
		wild_occ.append(Stub.voxel_occupancy(wp))
		wp.free()

	var pairs: Array = Stub.pairwise_silhouette_distances(wild_occ)
	t.check(pairs.size() >= 100, "wildform pair count (%d)" % pairs.size())
	var median: float = _median_pair_distance(pairs)
	t.check(median > wild_tau,
		"wildform median pairwise distance %.3f > %.2f" % [median, wild_tau])
	if wild_occ.size() >= 2:
		var d01: float = Stub.silhouette_distance(wild_occ[0], wild_occ[1])
		var d0n: float = Stub.silhouette_distance(
			wild_occ[0], wild_occ[wild_occ.size() - 1])
		t.check(d01 > 0.02 or d0n > 0.02,
			"first vs another wildform silhouette differs")

	host.queue_free()
	quit(t.finish())


func _habit_params(habit: String) -> Dictionary:
	var params: Dictionary = Stub.habit_exemplar(habit)
	if params.is_empty():
		return params
	params["asymmetry_seed"] = int(params.get("asymmetry_seed", 0))
	# Keep species_id (crypt/anubias/etc.) so enrich guild pins stay honest.
	# Transplant melt is bypassed inside Stub.make_plant via plant_age_s —
	# do not zero melt_susceptibility here (crypt enrich would bump it back).
	params.erase("adapter")
	return params


func _assert_habit_gate(t: TestSupport.Suite, habit: String, plant: Plant) -> void:
	match habit:
		"stem":
			t.check(plant.uses_stem_skeleton() or plant.leaf_form == "lance",
				"stem habit uses stem skeleton / lance form")
			t.check(not plant.is_carpet and not plant.is_epiphyte,
				"stem is not carpet/epiphyte")
		"rosette":
			t.check(plant._is_rosette or plant.leaf_form == "paddle",
				"rosette habit is rosette / paddle form")
			t.check(not plant.is_carpet and not plant.is_epiphyte,
				"rosette is not carpet/epiphyte")
		"rhizome_epiphyte":
			t.check(plant.is_epiphyte, "rhizome habit is_epiphyte")
			t.check(plant._rhizome_segments > 0
					or plant._rhizome_attach_points.size() > 0,
				"rhizome has attach / segment geometry")
		"carpet":
			t.check(plant.is_carpet, "carpet habit is_carpet")
		"ribbon":
			t.check(plant.leaf_form == "ribbon", "ribbon habit leaf_form=ribbon")


func _median_pair_distance(pairs: Array) -> float:
	if pairs.is_empty():
		return 0.0
	var dists: Array[float] = []
	for p in pairs:
		dists.append(float((p as Dictionary).get("d", 0.0)))
	dists.sort()
	var mid: int = dists.size() >> 1
	if dists.size() % 2 == 0:
		return 0.5 * (dists[mid - 1] + dists[mid])
	return dists[mid]
