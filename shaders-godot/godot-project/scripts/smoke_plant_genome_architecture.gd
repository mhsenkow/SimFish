extends SceneTree

# PA-A01 / PA-A02 / PA-A03 — architecture substrate on PlantGenome.
# Asserts DEFAULTS keys, enrich habit derivation, mutate ranges, Plant
# mirror round-trip, and save/load of architecture genes + meristem keys.

const PlantScript := preload("res://scripts/plant.gd")

const ARCH_KEYS: Array[String] = [
	"growth_habit", "sympodial", "internode_len", "branch_prob", "twist_per_node",
]


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_genome_architecture")

	# ---- DEFAULTS (zero-effect identity) ------------------------------------
	t.has_keys(PlantGenome.DEFAULTS, ARCH_KEYS, "DEFAULTS carries architecture keys")
	t.equals(String(PlantGenome.DEFAULTS.growth_habit), "", "habit default is empty (derive)")
	t.equals(bool(PlantGenome.DEFAULTS.sympodial), false, "sympodial default is monopodial")
	t.approx(float(PlantGenome.DEFAULTS.internode_len), 1.0, "internode_len identity is 1.0")
	t.approx(float(PlantGenome.DEFAULTS.branch_prob), 0.0, "branch_prob default is zero-effect")
	t.approx(float(PlantGenome.DEFAULTS.twist_per_node), 0.0, "twist_per_node default is 0")

	# ---- enrich derivation (PA-A01) -----------------------------------------
	var empty: Dictionary = PlantGenome.enrich({})
	t.equals(String(empty.growth_habit), PlantGenome.HABIT_ERECT,
		"empty src derives erect")
	t.has_keys(empty, ARCH_KEYS, "enrich fills architecture keys")

	var carpet: Dictionary = PlantGenome.enrich({"is_carpet": true, "leaf_form": "needle"})
	t.equals(String(carpet.growth_habit), PlantGenome.HABIT_CARPET,
		"is_carpet derives carpet habit")

	var epi: Dictionary = PlantGenome.enrich({"is_epiphyte": true, "leaf_form": "paddle"})
	t.equals(String(epi.growth_habit), PlantGenome.HABIT_EPIPHYTE,
		"is_epiphyte derives epiphyte (wins over paddle rosette)")

	var rosette: Dictionary = PlantGenome.enrich({"leaf_form": "paddle"})
	t.equals(String(rosette.growth_habit), PlantGenome.HABIT_ROSETTE,
		"paddle leaf_form derives rosette")

	var crypt: Dictionary = PlantGenome.enrich({
		"species_id": "crypt_wendtii", "leaf_form": "lance"})
	t.equals(String(crypt.growth_habit), PlantGenome.HABIT_ROSETTE,
		"crypt_* species_id derives rosette")

	var pinned: Dictionary = PlantGenome.enrich({
		"growth_habit": PlantGenome.HABIT_WEEPING, "is_carpet": true})
	t.equals(String(pinned.growth_habit), PlantGenome.HABIT_WEEPING,
		"explicit growth_habit wins over legacy bools")

	# ---- mutate / blend / drift ranges (PA-A02) -----------------------------
	var base: Dictionary = PlantGenome.enrich({
		"species_id": "stem_rotala",
		"leaf_form": "lance",
		"internode_len": 1.2,
		"branch_prob": 0.25,
		"twist_per_node": 0.05,
		"sympodial": false,
	})
	for _i in 40:
		var kid: Dictionary = PlantGenome.mutate(base, PlantGenome.REPRO_SEED)
		t.in_range(float(kid.internode_len), 0.0, 4.0, "mutate internode_len in range")
		t.in_range(float(kid.branch_prob), 0.0, 1.0, "mutate branch_prob in range")
		t.in_range(float(kid.twist_per_node), -1.5, 1.5, "mutate twist_per_node in range")
		t.check(kid.has("growth_habit") and String(kid.growth_habit) != "",
			"mutate keeps a resolved growth_habit")
		t.check(kid.has("sympodial"), "mutate keeps sympodial")

	var other: Dictionary = PlantGenome.enrich({
		"internode_len": 0.4,
		"branch_prob": 0.8,
		"twist_per_node": -0.1,
		"sympodial": true,
		"growth_habit": PlantGenome.HABIT_ROSETTE,
		"leaf_form": "paddle",
	})
	var blended: Dictionary = PlantGenome.blend(base, other, 2)
	t.in_range(float(blended.internode_len), 0.4, 1.2, "blend internode_len mid")
	t.in_range(float(blended.branch_prob), 0.25, 0.8, "blend branch_prob mid")
	t.check(blended.has("growth_habit"), "blend keeps growth_habit")
	t.check(PlantGenome.drift_distance(base, other) > 0.01,
		"architecture drift is non-zero across differing genomes")
	t.check(PlantGenome.drift_distance(base, base) < 0.02,
		"identical genomes have near-zero drift")

	# ---- Plant mirror + save funnel (PA-A03) --------------------------------
	var host := Node3D.new()
	host.name = "GenomeArchHost"
	root.add_child(host)

	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.init(4, {
		"leaf_form": "lance",
		"max_height": 10,
		"asymmetry_seed": 4242,
		"growth_habit": PlantGenome.HABIT_ERECT,
		"sympodial": true,
		"internode_len": 1.35,
		"branch_prob": 0.4,
		"twist_per_node": 0.12,
	})
	t.equals(p.growth_habit, PlantGenome.HABIT_ERECT, "Plant mirrors growth_habit")
	t.equals(p.sympodial, true, "Plant mirrors sympodial")
	t.approx(p.internode_len, 1.35, "Plant mirrors internode_len")
	t.approx(p.branch_prob, 0.4, "Plant mirrors branch_prob")
	t.approx(p.twist_per_node, 0.12, "Plant mirrors twist_per_node")

	var g: Dictionary = PlantGenome.from_plant(p)
	t.approx(float(g.internode_len), 1.35, "from_plant round-trips internode_len")
	t.equals(bool(g.sympodial), true, "from_plant round-trips sympodial")
	t.equals(String(g.growth_habit), PlantGenome.HABIT_ERECT,
		"from_plant round-trips growth_habit")

	var saved: Dictionary = p.to_save_dict()
	var ip: Dictionary = saved.get("init_params", {})
	t.has_keys(ip, ARCH_KEYS, "to_save_dict persists architecture genes in init_params")
	t.approx(float(ip.internode_len), 1.35, "saved internode_len")
	t.equals(bool(ip.sympodial), true, "saved sympodial")

	# Skeleton per-node length history (when stem skeleton is active).
	if p._is_stem_skeleton and p.skeleton.node_count() > 0:
		t.check(p.skeleton.node_len.size() == p.skeleton.node_count(),
			"skeleton node_len parallel to nodes")
		var sk: Dictionary = saved.get("skeleton", {})
		t.check(sk.has("len"), "skeleton save carries len")
		t.check((sk.get("len", []) as Array).size() == p.skeleton.node_count(),
			"saved len count matches node count")

	var q: Plant = PlantScript.new()
	host.add_child(q)
	q.apply_save_dict(saved)
	t.equals(q.growth_habit, PlantGenome.HABIT_ERECT, "reload keeps growth_habit")
	t.equals(q.sympodial, true, "reload keeps sympodial")
	t.approx(q.internode_len, 1.35, "reload keeps internode_len")
	t.approx(q.branch_prob, 0.4, "reload keeps branch_prob")
	t.approx(q.twist_per_node, 0.12, "reload keeps twist_per_node")

	# Legacy save without architecture keys loads with zero-effect defaults.
	var legacy: Plant = PlantScript.new()
	host.add_child(legacy)
	legacy.apply_save_dict({
		"id": "legacy",
		"pos": [0.0, 0.0, 0.0],
		"init_params": {"leaf_form": "lance", "max_height": 8, "asymmetry_seed": 7},
		"current_height": 2,
	})
	t.equals(legacy.growth_habit, PlantGenome.HABIT_ERECT,
		"legacy save derives erect for lance stem")
	t.equals(legacy.sympodial, false, "legacy save gets monopodial default")
	t.approx(legacy.internode_len, 1.0, "legacy save gets internode_len 1.0")
	t.approx(legacy.branch_prob, 0.0, "legacy save gets branch_prob 0")

	# Rhizome curl / segment census on epiphytes.
	var epi_p: Plant = PlantScript.new()
	host.add_child(epi_p)
	epi_p.init(3, {
		"leaf_form": "paddle",
		"is_epiphyte": true,
		"max_height": 8,
		"asymmetry_seed": 909,
	})
	t.equals(epi_p.growth_habit, PlantGenome.HABIT_EPIPHYTE,
		"epiphyte plant resolves epiphyte habit")
	t.check(epi_p._rhizome_segments > 0, "epiphyte has rhizome segments")
	var curl0: float = epi_p._rhizome_curl()
	var epi_saved: Dictionary = epi_p.to_save_dict()
	t.check(epi_saved.has("_rhizome_curl"), "save carries rhizome curl")
	t.check(epi_saved.has("_rhizome_segments"), "save carries rhizome segment count")
	t.approx(float(epi_saved._rhizome_curl), curl0, "saved curl matches live")

	var epi_q: Plant = PlantScript.new()
	host.add_child(epi_q)
	epi_q.apply_save_dict(epi_saved)
	t.approx(epi_q._rhizome_curl(), curl0, "reload restores rhizome curl")
	t.check(epi_q._rhizome_segments >= 1, "reload keeps a rhizome segment census")

	print("SMOKE_PLANT_GENOME_ARCHITECTURE_OK")
	quit(t.finish())
