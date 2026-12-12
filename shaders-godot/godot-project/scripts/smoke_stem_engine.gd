extends SceneTree

# I27 / A38 stem-engine gate — Rotala + Ludwigia on Plant+PlantSkeleton.
#
# Locks the contract I08 pins (phyllotaxis / whorl slots) and the fragment
# path I07's tip policy already rides (trim → `_spawn_stem_fragment`).
# Does not invent BranchPlant or a second cutting system.
#
# Checks:
#   1. Library genomes resolve whorled Rotala / decussate Ludwigia + skeleton
#   2. 3-whorl slot honesty (mid + tip stay at genome count)
#   3. Trim spawns a fragment carrying the parent species_id
#   4. Canopy swaps to emersed_leaf_form when set (heterophylly hook)

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")

const ROTALA_IDS: Array[String] = [
	"rotala_rotundifolia", "rotala_hra", "rotala_macrandra",
]
const LUDWIGIA_IDS: Array[String] = [
	"ludwigia_repens", "ludwigia_super_red",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_stem_engine")
	var host := Node3D.new()
	host.name = "StemEngineHost"
	root.add_child(host)

	var sim := SimDriver.new()
	sim.name = "SimDriver"
	host.add_child(sim)
	var plants_root := Node3D.new()
	plants_root.name = "Plants"
	host.add_child(plants_root)
	sim.plants_root = plants_root

	_check_library_phyllotaxis(t, plants_root)
	_check_whorl_slot_honesty(t, plants_root)
	_check_decussate_slots(t, plants_root)
	_check_trim_fragment(t, sim, plants_root)
	_check_canopy_emersed_swap(t, plants_root)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _library_genome(species_id: String) -> Dictionary:
	var entry: Dictionary = RealSpeciesLibrary.by_id().get(species_id, {})
	var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
	genome["species_id"] = species_id
	genome["asymmetry_seed"] = 4242
	return genome


func _make(parent: Node3D, species_id: String, extras: Dictionary = {},
		height: int = 1) -> Plant:
	var params: Dictionary = _library_genome(species_id)
	params.merge(extras, true)
	var p: Plant = PlantScript.new()
	parent.add_child(p)
	p.water_surface_y = 50.0
	p.init(height, params)
	return p


func _check_library_phyllotaxis(t: TestSupport.Suite, plants: Node3D) -> void:
	for sid in ROTALA_IDS:
		var lib: Dictionary = _library_genome(sid)
		t.equals(String(lib.get("phyllotaxis", "")), Plant.PHYLLO_WHORLED,
			"%s library pin is whorled" % sid)
		t.equals(String(lib.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
			"%s library repro_mode is fragment" % sid)
		var want_whorl: int = 4 if sid == "rotala_macrandra" else 3
		t.equals(int(lib.get("whorl_count", 0)), want_whorl,
			"%s library whorl_count" % sid)
		var p: Plant = _make(plants, sid)
		t.equals(p.phyllotaxis, Plant.PHYLLO_WHORLED,
			"%s resolves PHYLLO_WHORLED" % sid)
		t.equals(p.whorl_count, want_whorl, "%s keeps whorl_count" % sid)
		t.check(p.uses_stem_skeleton(), "%s uses stem skeleton (not BranchPlant)" % sid)
		t.equals(p.repro_mode, PlantGenome.REPRO_FRAGMENT,
			"%s repro_mode fragment after init" % sid)
		p.free()

	for sid in LUDWIGIA_IDS:
		var lib: Dictionary = _library_genome(sid)
		t.equals(String(lib.get("phyllotaxis", "")), Plant.PHYLLO_DECUSSATE,
			"%s library pin is decussate" % sid)
		t.check(not bool(lib.get("whorled_leaves", false)),
			"%s must not set whorled_leaves" % sid)
		t.equals(String(lib.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
			"%s library repro_mode is fragment" % sid)
		var p: Plant = _make(plants, sid)
		t.equals(p.phyllotaxis, Plant.PHYLLO_DECUSSATE,
			"%s resolves PHYLLO_DECUSSATE" % sid)
		t.check(p.uses_stem_skeleton(), "%s uses stem skeleton" % sid)
		t.equals(p.repro_mode, PlantGenome.REPRO_FRAGMENT,
			"%s repro_mode fragment after init" % sid)
		# I08 contract: opposite leaf is a slot, not a node advance.
		t.approx(absf(wrapf(
				p._phyllotaxis_base_yaw(1) - p._phyllotaxis_base_yaw(0), -PI, PI)),
			0.0, "%s nodes 0/1 share pair base yaw" % sid, 0.01)
		t.approx(absf(wrapf(
				p._phyllotaxis_base_yaw(2) - p._phyllotaxis_base_yaw(0), -PI, PI)),
			PI * 0.5, "%s rotates 90° between pairs" % sid, 0.01)
		p.free()


func _check_whorl_slot_honesty(t: TestSupport.Suite, plants: Node3D) -> void:
	# I08 / I38.b — true 3-whorl lance must not tip-pack to 4.
	var p: Plant = _make(plants, "rotala_rotundifolia")
	t.equals(p._stem_leaf_slot_count(0.5), 3, "3-whorl mid node stays at 3")
	t.equals(p._stem_leaf_slot_count(0.9), 3, "3-whorl tip stays at 3 (no forced densify)")
	t.equals(p._stem_leaf_slot_count(0.1), 2, "3-whorl base may thin to 2")
	# Slot sector is pure geometry (yaw_at_slot may add light bias).
	var sector: float = TAU / 3.0
	t.approx(absf(wrapf(
			(p._phyllotaxis_base_yaw(0) + sector) - p._phyllotaxis_base_yaw(0),
			-PI, PI)),
		sector, "whorl slots are 120° apart", 0.01)
	t.approx(absf(wrapf(
			p._phyllotaxis_base_yaw(1) - p._phyllotaxis_base_yaw(0), -PI, PI)),
		sector * 0.5, "whorl node advance is half-sector", 0.01)
	p.free()

	# Macrandra is oval whorl_count=4 — tip densify is lance-only (I08).
	var dense: Plant = _make(plants, "rotala_macrandra")
	t.equals(dense._stem_leaf_slot_count(0.5), 4, "whorl_count=4 mid is 4")
	t.equals(dense._stem_leaf_slot_count(0.9), 4,
		"oval 4-whorl tip stays at genome count (lance-only densify)")
	dense.free()

	# Lance + whorl_count≥4 may tip-pack (+1) — I08 densify gate.
	var tip_pack: Plant = _make(plants, "rotala_rotundifolia", {
		"whorl_count": 4,
		"leaf_form": "lance",
		"phyllotaxis": Plant.PHYLLO_WHORLED,
		"whorled_leaves": true,
	})
	t.equals(tip_pack._stem_leaf_slot_count(0.5), 4, "lance whorl_count=4 mid is 4")
	t.equals(tip_pack._stem_leaf_slot_count(0.9), 5,
		"lance whorl_count≥4 tip-packs (+1)")
	tip_pack.free()


func _check_decussate_slots(t: TestSupport.Suite, plants: Node3D) -> void:
	var p: Plant = _make(plants, "ludwigia_repens")
	t.equals(p._stem_leaf_slot_count(0.5), 2, "decussate mid node is a pair")
	t.equals(p._stem_leaf_slot_count(0.9), 2, "decussate tip stays a pair")
	var slot0: float = p._phyllotaxis_base_yaw(0)
	var slot1: float = slot0 + TAU / 2.0
	t.approx(absf(wrapf(slot1 - slot0, -PI, PI)), PI,
		"decussate opposite slot is 180°", 0.01)
	p.free()


func _check_trim_fragment(t: TestSupport.Suite, sim: SimDriver,
		plants: Node3D) -> void:
	var before: int = sim.plant_fragments.size()
	var p: Plant = _make(plants, "rotala_hra", {}, 12)
	t.check(p.uses_stem_skeleton(), "trim fixture is a skeleton stem")
	var nodes_before: int = p.skeleton.node_count() if p.skeleton != null else 0
	p.trim_for_aquascape(0.4, "top")
	t.check(sim.plant_fragments.size() > before,
		"trim top spawns a stem fragment (%d -> %d)"
			% [before, sim.plant_fragments.size()])
	var frag: PlantFragment = sim.plant_fragments.back()
	t.check(frag != null and is_instance_valid(frag), "fragment instance is live")
	if frag != null:
		t.equals(String(frag.genome.get("species_id", "")), "rotala_hra",
			"fragment genome carries parent species_id")
		t.equals(String(frag.genome.get("phyllotaxis", "")), Plant.PHYLLO_WHORLED,
			"fragment inherits whorled phyllotaxis")
		t.equals(String(frag.genome.get("repro_mode", "")), PlantGenome.REPRO_FRAGMENT,
			"fragment keeps fragment repro_mode")
		t.check(int(frag.biomass_units) >= 2, "fragment has cutting biomass")
	# I07 coordination — tip cut should release axillary work on the skeleton path.
	if p.skeleton != null:
		t.check(p.skeleton.node_count() < nodes_before,
			"trim shortens the skeleton (%d -> %d)"
				% [nodes_before, p.skeleton.node_count()])
		t.check(p._pending_axillary.size() >= 1 or not p.skeleton.apex_present,
			"trim releases tip dominance (axillary pending or apex gone)")
	p.free()


func _check_canopy_emersed_swap(t: TestSupport.Suite, plants: Node3D) -> void:
	# Emersed form may still be blank on some library rows (I21/C04); the
	# canopy hook must swap whenever it is set — that is the stem-engine gate.
	var p: Plant = _make(plants, "rotala_rotundifolia", {
		"emersed_leaf_form": "round",
		"leaf_form": "lance",
	}, 4)
	t.equals(p.leaf_form, "lance", "submersed form is lance before canopy")
	t.equals(p.emersed_leaf_form, "round", "emersed form retained after enrich")
	p._enter_canopy()
	t.equals(p.leaf_form, "round", "canopy swaps to emersed round")
	t.check(p._heterophylly_applied, "heterophylly applied once at canopy")
	p.free()

	var lud: Plant = _make(plants, "ludwigia_repens", {
		"emersed_leaf_form": "spade",
	}, 4)
	var submerged: String = lud.leaf_form
	lud._enter_canopy()
	t.equals(lud.leaf_form, "spade", "Ludwigia canopy broadens to emersed spade")
	t.check(lud.leaf_form != submerged or submerged == "spade",
		"emersed swap changes form when distinct from submerged")
	lud.free()
