# Headless smoke: spawn one floater per morph, tick 60 sim-seconds, assert alive.
# PA-B10 floater slice — also pins root_habit / division_mode morph honesty.
extends SceneTree

const MORPHS: Array[String] = [
	"duckweed", "frogbit", "salvinia", "water_lettuce", "red_root",
	"azolla", "water_hyacinth", "water_spangle", "lily_pad", "riccia",
]

const EXPECTED_HABIT: Dictionary = {
	"duckweed": [FloaterGenome.ROOT_SINGLE, FloaterGenome.DIV_POUCH_BUD],
	"azolla": [FloaterGenome.ROOT_SINGLE, FloaterGenome.DIV_POUCH_BUD],
	"frogbit": [FloaterGenome.ROOT_CURTAIN, FloaterGenome.DIV_RIM_OFFSET],
	"water_lettuce": [FloaterGenome.ROOT_CURTAIN, FloaterGenome.DIV_RIM_OFFSET],
	"water_hyacinth": [FloaterGenome.ROOT_CURTAIN, FloaterGenome.DIV_RIM_OFFSET],
	"red_root": [FloaterGenome.ROOT_CURTAIN, FloaterGenome.DIV_RIM_OFFSET],
	"salvinia": [FloaterGenome.ROOT_FALSE_LEAF, FloaterGenome.DIV_RHIZOME_FRAGMENT],
	"water_spangle": [FloaterGenome.ROOT_FALSE_LEAF, FloaterGenome.DIV_RHIZOME_FRAGMENT],
	"riccia": [FloaterGenome.ROOT_NONE, FloaterGenome.DIV_THALLUS_FORK],
	"lily_pad": [FloaterGenome.ROOT_SINGLE, FloaterGenome.DIV_RIM_OFFSET],
}

const DURATION: float = 60.0
const WATER_Y: float = 5.0


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_floaters_v2")
	_assert_genome_honesty(t)
	var floaters: Array = []
	for morph in MORPHS:
		var fp := FloatingPlant.new()
		root.add_child(fp)
		fp.position = Vector3(randf_range(-2.0, 2.0), WATER_Y - 0.05, randf_range(-1.0, 1.0))
		fp.init_genome(FloaterGenome.enrich({
			"morph": morph,
			"leaf_size": 0.28,
			"leaf_count": 4,
			"spread_rate": 1.1,
		}))
		_assert_instance_honesty(t, fp, morph)
		_assert_root_mesh_honesty(t, fp, morph)
		floaters.append(fp)
	print("[smoke_floaters_v2] spawned %d floaters" % floaters.size())
	var elapsed: float = 0.0
	var dt: float = 0.1
	while elapsed < DURATION:
		for fp in floaters:
			if is_instance_valid(fp):
				fp.tick(dt, null, null)
		elapsed += dt
	var live: int = 0
	var total_biomass: float = 0.0
	for fp in floaters:
		if is_instance_valid(fp) and not fp.should_remove():
			live += 1
			total_biomass += fp.biomass()
	t.check(live > 0 and total_biomass > 0.0,
		"live floaters after tick (live=%d biomass=%.2f)" % [live, total_biomass])
	_assert_division_offsets(t)
	print("[smoke_floaters_v2] OK live=%d biomass=%.2f" % [live, total_biomass])
	quit(t.finish())


func _assert_genome_honesty(t: TestSupport.Suite) -> void:
	for morph in MORPHS:
		var want: Array = EXPECTED_HABIT[morph]
		var e: Dictionary = FloaterGenome.enrich({"morph": morph})
		t.check(String(e.root_habit) == String(want[0]),
			"%s root_habit=%s want=%s" % [morph, e.root_habit, want[0]])
		t.check(String(e.division_mode) == String(want[1]),
			"%s division_mode=%s want=%s" % [morph, e.division_mode, want[1]])
		# Stale / mismatched flags must not survive enrich.
		var forced: Dictionary = FloaterGenome.enrich({
			"morph": morph,
			"root_habit": FloaterGenome.ROOT_CURTAIN,
			"division_mode": FloaterGenome.DIV_THALLUS_FORK,
		})
		t.check(String(forced.root_habit) == String(want[0]),
			"%s enrich re-derives root_habit" % morph)
		t.check(String(forced.division_mode) == String(want[1]),
			"%s enrich re-derives division_mode" % morph)
	_assert_mutate_morph_hop_honesty(t)


func _assert_mutate_morph_hop_honesty(t: TestSupport.Suite) -> void:
	# I48 — duplicate_mutate morph hops must re-pin root_habit / division_mode
	# (not keep the parent's flags). ~4% hop rate → scan seeds until a hop
	# lands on a morph whose habits differ from the parent (azolla shares
	# duckweed's pair, so skip that case).
	var from_m: String = "duckweed"
	var src: Dictionary = FloaterGenome.enrich({"morph": from_m})
	var parent_want: Array = EXPECTED_HABIT[from_m]
	var hopped: bool = false
	for i in 1200:
		seed(i * 7919 + 42)
		var kid: Dictionary = FloaterGenome.duplicate_mutate(src, 3)
		var kid_morph: String = String(kid.morph)
		if kid_morph == from_m or not EXPECTED_HABIT.has(kid_morph):
			continue
		var want: Array = EXPECTED_HABIT[kid_morph]
		if String(want[0]) == String(parent_want[0]) \
				and String(want[1]) == String(parent_want[1]):
			continue
		hopped = true
		t.check(String(kid.root_habit) == String(want[0]),
			"mutate hop %s→%s root_habit=%s want=%s" % [
				from_m, kid_morph, kid.root_habit, want[0]])
		t.check(String(kid.division_mode) == String(want[1]),
			"mutate hop %s→%s division_mode=%s want=%s" % [
				from_m, kid_morph, kid.division_mode, want[1]])
		break
	t.check(hopped, "duplicate_mutate produced a habit-changing morph hop")
	# init_genome / World path: enrich always re-derives even if mutate leaked.
	var via_enrich: Dictionary = FloaterGenome.enrich({
		"morph": "salvinia",
		"root_habit": FloaterGenome.ROOT_SINGLE,
		"division_mode": FloaterGenome.DIV_POUCH_BUD,
	})
	var sal: Array = EXPECTED_HABIT["salvinia"]
	t.check(String(via_enrich.root_habit) == String(sal[0]),
		"enrich after hop pins salvinia root_habit")
	t.check(String(via_enrich.division_mode) == String(sal[1]),
		"enrich after hop pins salvinia division_mode")


func _assert_instance_honesty(t: TestSupport.Suite, fp: FloatingPlant, morph: String) -> void:
	var want: Array = EXPECTED_HABIT[morph]
	t.check(fp.root_habit == String(want[0]),
		"%s instance root_habit=%s" % [morph, fp.root_habit])
	t.check(fp.division_mode == String(want[1]),
		"%s instance division_mode=%s" % [morph, fp.division_mode])
	var roundtrip: Dictionary = FloaterGenome.from_floater(fp)
	t.check(String(roundtrip.root_habit) == String(want[0]),
		"%s from_floater root_habit" % morph)
	t.check(String(roundtrip.division_mode) == String(want[1]),
		"%s from_floater division_mode" % morph)


func _assert_root_mesh_honesty(t: TestSupport.Suite, fp: FloatingPlant, morph: String) -> void:
	var true_roots: int = 0
	var false_roots: int = 0
	var curtain: int = 0
	for c in fp.get_children():
		if not (c is MeshInstance3D):
			continue
		var n: String = String(c.name)
		if n == "root_curtain":
			curtain += 1
		elif n.begins_with("false_root"):
			false_roots += 1
		elif n.begins_with("root"):
			true_roots += 1
	match String(EXPECTED_HABIT[morph][0]):
		FloaterGenome.ROOT_NONE:
			t.check(true_roots == 0 and false_roots == 0 and curtain == 0,
				"%s rhizoid-free (roots=%d false=%d curtain=%d)" % [
					morph, true_roots, false_roots, curtain])
		FloaterGenome.ROOT_FALSE_LEAF:
			t.check(false_roots > 0 and true_roots == 0 and curtain == 0,
				"%s false-root leaf (false=%d roots=%d)" % [morph, false_roots, true_roots])
		FloaterGenome.ROOT_SINGLE:
			t.check(true_roots == 1 and curtain == 0,
				"%s single root count=%d curtain=%d" % [morph, true_roots, curtain])
		FloaterGenome.ROOT_CURTAIN:
			t.check(curtain >= 1,
				"%s curtain present (curtain=%d)" % [morph, curtain])


func _assert_division_offsets(t: TestSupport.Suite) -> void:
	# Force SWELL→DETACH once per mode and check offset axes are morph-true.
	var cases: Array = [
		["duckweed", FloaterGenome.DIV_POUCH_BUD],
		["salvinia", FloaterGenome.DIV_RHIZOME_FRAGMENT],
		["riccia", FloaterGenome.DIV_THALLUS_FORK],
		["frogbit", FloaterGenome.DIV_RIM_OFFSET],
	]
	for case in cases:
		var morph: String = String(case[0])
		var mode: String = String(case[1])
		var fp := FloatingPlant.new()
		root.add_child(fp)
		fp.init_genome(FloaterGenome.enrich({
			"morph": morph,
			"leaf_size": 0.4,
			"leaf_count": 4,
			"spread_rate": 3.0,
		}))
		fp.vitality = 1.0
		fp._neighbor_density = 0.0
		fp.bud_stage = FloatingPlant.BudStage.SWELL
		fp.bud_timer = 3.0
		fp._tick_budding(0.1, 1.0, 1.0)
		t.check(fp.has_pending_bud(), "%s detach produced pending bud" % morph)
		if fp.has_pending_bud():
			var bud: Dictionary = fp.consume_pending_bud()
			var off: Vector3 = bud.get("offset", Vector3.ZERO)
			t.check(off.length() > 0.05, "%s detach offset non-zero (%.3f)" % [morph, off.length()])
			t.check(String(bud.get("division_mode", "")) == mode,
				"%s pending bud carries division_mode" % morph)
			# Pouch stays near-lateral; rhizome fragment prefers |z|; fork prefers angled.
			match mode:
				FloaterGenome.DIV_RHIZOME_FRAGMENT:
					t.check(absf(off.z) >= absf(off.x) * 0.85,
						"%s rhizome fragment |z|>=|x| (off=%s)" % [morph, str(off)])
				FloaterGenome.DIV_POUCH_BUD:
					t.check(absf(off.x) >= absf(off.z) * 0.75,
						"%s pouch bud lateral (off=%s)" % [morph, str(off)])
		fp.queue_free()
