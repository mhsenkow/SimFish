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
	await process_frame
	var t := TestSupport.Suite.new("smoke_floaters_v2")
	_assert_genome_honesty(t)
	_assert_pad_geometry(t)
	_assert_lifecycle(t)
	_assert_root_pose(t)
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
		if morph == "water_lettuce":
			_assert_rib_alignment(t, fp)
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


func _assert_pad_geometry(t: TestSupport.Suite) -> void:
	var small := FloatingPlant.new()
	var twin := FloatingPlant.new()
	var large := FloatingPlant.new()
	for fp in [small, twin, large]:
		root.add_child(fp)
		fp.init_genome({"morph": "lily_pad", "leaf_count": 3,
			"leaf_size": 0.50 if fp == large else 0.25})
	var pad := small.get_child(0) as MeshInstance3D
	var other := twin.get_child(0) as MeshInstance3D
	var big := large.get_child(0) as MeshInstance3D
	t.equals(small.get_child_count(), 4, "three whole pads and one stem")
	t.check(pad.mesh == other.mesh, "twins reuse the pad surface")
	t.approx(big.mesh.get_aabb().size.x, pad.mesh.get_aabb().size.x * 2.0,
		"pad radius follows leaf size across shell cache hits")
	var arrays := pad.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var has_notch := true
	var up := false
	var down := false
	for i in vertices.size():
		var v := vertices[i]
		if v.x > 0.01 and absf(v.z) < v.x * 0.3:
			has_notch = false
		up = up or normals[i].y > 0.95
		down = down or normals[i].y < -0.95
	t.check(has_notch and up and down, "notched pad has a lit top and shaded underside")
	var mat := other.material_override as ShaderMaterial
	var before: Color = mat.get_shader_parameter("albedo")
	small._set_foliage_albedo(pad, Color.RED)
	t.equals(mat.get_shader_parameter("albedo"), before, "one pad cannot recolor another")
	t.check(float(mat.get_shader_parameter("leaf_radial_veins")) > 0.0, "pad has radial veins")
	for fp in [small, twin, large]:
		fp.free()


func _assert_rib_alignment(t: TestSupport.Suite, fp: FloatingPlant) -> void:
	var blade: MeshInstance3D
	var ribs := 0
	for child in fp.get_children():
		if not String(child.name).begins_with("leaf"):
			continue
		if not child.has_meta("blade_rib"):
			blade = child
			continue
		var local: Vector3 = blade.transform.affine_inverse() * child.position
		var size := (blade.mesh as BoxMesh).size
		t.check(is_equal_approx(local.y, size.y * 0.5) and absf(local.z) < size.z * 0.5,
			"rib lies on the blade's upper surface")
		ribs += 1
	t.equals(ribs, 15, "five cupped leaves each carry three ribs")


class Night extends Node:
	var bloom_intensity := 0.0

	func daylight() -> float:
		return 0.0

	func irradiance() -> float:
		return 0.0


func _assert_lifecycle(t: TestSupport.Suite) -> void:
	var wetland := FloatingPlant.new()
	root.add_child(wetland)
	wetland.init_genome({"morph": "water_hyacinth", "spread_rate": 1.2,
		"turion_buried": true, "turion_age_s": 24.0, "turion_recovery_ticks": 12,
		"bud_timer": 2.2, "tether_timer": 4.1, "id": "hyacinth"})
	var saved := wetland.to_state()
	var revived := FloatingPlant.new()
	root.add_child(revived)
	revived.init_genome(saved)
	t.check(not revived.visible and not revived.is_surface_active(), "buried clump restores hidden")
	t.approx(revived.turion_age_s, 24.0, "dormancy age survives save")
	t.approx(revived.bud_timer, 2.2, "budding timer survives save")
	t.approx(revived.tether_timer, 4.1, "daughter does not restart tether")
	t.equals(revived.id, "hyacinth", "identity precedes visual build")
	t.approx(wetland.spread_rate, 0.9, "apply hyacinth spread bias once")
	t.approx(revived.spread_rate, wetland.spread_rate, "restore retains spread rate")
	t.approx(float(revived.get_genome().spread_rate), wetland.spread_rate, "cloning retains spread rate")
	# Use real world orchestration without booting a save or spawning founders.
	var world: Node3D = load("res://scripts/world.gd").new()
	world.restore_floaters([])
	t.equals(world.floater_total(), 0, "intentionally cleared surface stays empty")
	world._floaters.append(revived)
	world._floater_growth_step()
	t.check(revived.visible and revived.is_surface_active(), "world lets a warm, lit turion resurface")
	t.equals(world.floater_count(), 1, "surfaced clump contributes to coverage")
	world._floater_growth_step()
	t.approx(revived._neighbor_density, 0.0, "a lone plant cannot shade itself")
	world._floater_vel[revived.get_instance_id()] = Vector3.RIGHT
	var original := revived.position
	world._drift_floaters(0.0)
	t.equals(revived.position, original, "pause suspends drift even with stored momentum")
	world.free()
	revived.free()
	wetland.free()

	var fp := FloatingPlant.new()
	root.add_child(fp)
	fp.init_genome({"morph": "frogbit", "bud_stage": FloatingPlant.BudStage.SWELL,
		"flower_stage": FloatingPlant.FlowerStage.OPEN})
	var parts := fp.get_child_count()
	fp.tick(3.0, null, null)
	t.check(fp.has_pending_bud() and fp.get_child_count() < parts, "daughter detaches visually")
	t.check(fp.has_node("flower_center"), "open flower remains during daylight")
	var night := Night.new()
	fp.vitality = 0.2
	fp.tick(3.0, null, night)
	t.check(not fp.has_node("flower"), "flower geometry clears at night")
	t.in_range(fp.surface_sink(), 0.0, 0.02, "wilting stays within surface dip")
	fp.vitality = 1.0
	fp.tick(3.0, null, night)
	t.in_range(fp.surface_sink(), 0.0, 0.002, "recovery cannot overshoot waterline")
	t.check(absf(fp.rotation.x) < 0.02, "recovered plant levels out")
	night.free()
	fp.free()

func _assert_root_pose(t: TestSupport.Suite) -> void:
	for morph in ["frogbit", "water_hyacinth", "salvinia", "duckweed", "riccia"]:
		var fp := FloatingPlant.new()
		root.add_child(fp)
		fp.init_genome({"morph": morph, "leaf_size": 0.3, "leaf_count": 6,
			"flower_stage": FloatingPlant.FlowerStage.OPEN if morph in ["frogbit", "water_hyacinth"] else 0})
		if morph == "frogbit":
			t.check(fp.has_node("petal_2"), "three frogbit petals")
		if morph == "water_hyacinth":
			t.check(fp.has_node("floret_4"), "five hyacinth florets")
		if morph == "salvinia":
			t.check(fp.has_node("Rhizome"), "floating fern has a shared rhizome")
		var before := fp.root_world_positions()
		if morph == "riccia":
			t.check(before.is_empty(), "rootless thalli do not attract shrimp to imaginary roots")
		else:
			t.check(not before.is_empty(), "%s exposes real grazing sites" % morph)
			fp.root_length_current *= 1.2
			fp._pose_roots(Vector3.ZERO)
			var after := fp.root_world_positions()
			t.check(after[0].y < before[0].y, "%s lengthens from its crown" % morph)
			fp._pose_roots(Vector3.ZERO)
			t.equals(fp.root_world_positions(), after, "%s pose does not accumulate stretch" % morph)
		fp.free()
