extends SceneTree

# PLANT_SYSTEMS #50 + I47 Walstad succession genome tags.
# Synthetic lots prove bias math; library genomes prove production tags fire.

const RealSpeciesLibrary = preload("res://scripts/real_species_library.gd")

class LineageWorld extends Node3D:
	var plant_lineages := PlantLineageRegistry.new()


func _library_enriched(species_id: String) -> Dictionary:
	var entry: Dictionary = RealSpeciesLibrary.by_id().get(species_id, {})
	var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
	genome["species_id"] = species_id
	genome["category"] = String(entry.get("category", ""))
	return PlantGenome.enrich(genome)


func _init() -> void:
	var failed: Array[String] = []
	var grid := SubstrateGrid.new()
	root.add_child(grid)
	grid.init(2.0, 2.0, 1.0)
	var p := Vector3.ZERO
	grid.add_seed_lot_at(p, {
		"species_id": "pioneer",
		"succession_stage": 0.0,
		"disturbance_affinity": 1.0,
	}, 0.35)
	grid.add_seed_lot_at(p, {
		"species_id": "climax",
		"succession_stage": 1.0,
		"disturbance_affinity": 0.0,
	}, 0.35)
	grid.add_seed_lot_at(p, {
		"species_id": "dormant",
		"succession_stage": 0.0,
		"disturbance_affinity": 1.0,
	}, 0.25, {"min_age_s": 100.0})
	grid.note_disturbance_at(p, 0.9)
	var blocked: Dictionary = grid.take_eligible_seed_lot_at(
		p, 0.1, {"daylight": 1.0, "nutrient_ok": false})
	TestSupport.check(failed, blocked.is_empty(), "bias never overrides environment")
	var chosen: Dictionary = grid.take_eligible_seed_lot_at(
		p, 0.1, {"daylight": 1.0, "nutrient_ok": true})
	TestSupport.check(failed, chosen.get("genome", {}).get("species_id", "") == "pioneer",
		"disturbed young cell favors eligible pioneer")
	TestSupport.check(failed, chosen.get("genome", {}).get("species_id", "") != "dormant",
		"dormancy remains a hard eligibility gate")

	# I47 — live library tags (stem pioneer vs crypt climax) drive seed bias.
	var stem: Dictionary = _library_enriched("rotala_rotundifolia")
	var crypt: Dictionary = _library_enriched("crypt_wendtii_green")
	var anubias: Dictionary = _library_enriched("anubias_barteri")
	TestSupport.check(failed, float(stem.get("succession_stage", 0.5)) < 0.35,
		"library stem is pioneer-tagged")
	TestSupport.check(failed, float(stem.get("disturbance_affinity", 0.5)) > 0.70,
		"library stem prefers disturbance")
	TestSupport.check(failed, float(crypt.get("succession_stage", 0.5)) > 0.70,
		"library crypt is climax-tagged")
	TestSupport.check(failed, float(anubias.get("succession_stage", 0.5)) > 0.75,
		"library anubias is climax-tagged")
	TestSupport.check(failed,
		float(stem.succession_stage) + 0.35 < float(crypt.succession_stage),
		"stem pioneer vs crypt climax diverge")

	var lib_grid := SubstrateGrid.new()
	root.add_child(lib_grid)
	lib_grid.init(2.0, 2.0, 1.0)
	var lp := Vector3(0.5, 0.0, 0.5)
	lib_grid.add_seed_lot_at(lp, stem, 0.40)
	lib_grid.add_seed_lot_at(lp, crypt, 0.40)
	lib_grid.note_disturbance_at(lp, 0.95)
	var young: Dictionary = lib_grid.take_eligible_seed_lot_at(
		lp, 0.1, {"daylight": 1.0, "nutrient_ok": true})
	TestSupport.check(failed,
		String(young.get("genome", {}).get("species_id", "")) == "rotala_rotundifolia",
		"disturbed young cell prefers library stem over crypt")

	var mature_grid := SubstrateGrid.new()
	root.add_child(mature_grid)
	mature_grid.init(2.0, 2.0, 1.0)
	var mp := Vector3(1.0, 0.0, 1.0)
	mature_grid.add_seed_lot_at(mp, stem.duplicate(true), 0.40)
	mature_grid.add_seed_lot_at(mp, crypt.duplicate(true), 0.40)
	# Force climax-stable clocks (maturity channel is public; no disturbance).
	var mc: Vector2i = mature_grid._cell_at(mp)
	mature_grid.cell_maturity[mc.x][mc.y] = 1.0
	mature_grid.cell_disturbance[mc.x][mc.y] = 0.0
	var mature: Dictionary = mature_grid.take_eligible_seed_lot_at(
		mp, 0.1, {"daylight": 1.0, "nutrient_ok": true})
	TestSupport.check(failed,
		String(mature.get("genome", {}).get("species_id", "")) == "crypt_wendtii_green",
		"mature stable cell prefers library crypt over stem")

	# Enrich category derivation for untagged cohort (buce uses guild default).
	var buce: Dictionary = PlantGenome.enrich({
		"species_id": "buce_kedagang",
		"category": "buce",
		"is_epiphyte": true,
		"leaf_form": "oval",
	})
	TestSupport.check(failed, float(buce.succession_stage) > 0.75,
		"untagged buce derives climax succession_stage")
	TestSupport.check(failed, float(buce.disturbance_affinity) < 0.30,
		"untagged buce derives low disturbance_affinity")

	var saved_grid: Dictionary = grid.to_save_dict()
	var restored_grid := SubstrateGrid.new()
	root.add_child(restored_grid)
	restored_grid.init(2.0, 2.0, 1.0)
	restored_grid.apply_save_dict(saved_grid)
	TestSupport.check(failed, is_equal_approx(restored_grid.get_cell_maturity_at(p),
		grid.get_cell_maturity_at(p)), "cell maturity roundtrip")
	TestSupport.check(failed, is_equal_approx(restored_grid.get_cell_disturbance_at(p),
		grid.get_cell_disturbance_at(p)), "cell disturbance roundtrip")

	var registry := PlantLineageRegistry.new()
	var genome := {"species_id": "pioneer", "generation": 2}
	var lid: String = registry.record_germination(genome, "2:2")
	registry.register_genome(genome, 77)
	registry.record_establishment(77, "2:2")
	registry.unregister_plant(77)
	var entry: Dictionary = registry.get_entry(lid)
	TestSupport.check(failed, int(entry.get("germinations", 0)) == 1,
		"germination recorded")
	TestSupport.check(failed, int(entry.get("establishments", 0)) == 1,
		"establishment recorded")
	TestSupport.check(failed, int(entry.get("extinctions", 0)) == 1,
		"local extinction recorded")

	# Production-shaped ownership: World -> Plants -> Plant. Initialization,
	# establishment, and death must resolve the registry through the container.
	var world := LineageWorld.new()
	root.add_child(world)
	var plants := Node3D.new()
	plants.name = "Plants"
	world.add_child(plants)
	var live := Plant.new()
	live.plant_name = "Ledger Plant"
	plants.add_child(live)
	var live_genome := {
		"plant_name": "Ledger Plant",
		"species_id": "production_shape",
		"is_epiphyte": true,
		"from_seed_bank": true,
		"lineage_cell": "3:4",
	}
	world.plant_lineages.record_germination(live_genome, "3:4")
	live.init(0, live_genome)
	live.init(0, live_genome) # spawn/load retries remain idempotent
	var live_lid: String = PlantLineageRegistry.lineage_id_for(live_genome)
	var live_entry: Dictionary = world.plant_lineages.get_entry(live_lid)
	TestSupport.check(failed, int(live_entry.get("count", 0)) == 1,
		"nested production plant registers exactly once")
	TestSupport.check(failed, int(live_entry.get("establishments", 0)) == 1,
		"nested production plant establishes exactly once")
	live._on_death()
	live._on_death()
	live_entry = world.plant_lineages.get_entry(live_lid)
	TestSupport.check(failed, int(live_entry.get("count", 0)) == 0
			and int(live_entry.get("extinctions", 0)) == 1,
		"nested production plant unregisters with one extinction")
	world.free()

	for i in 300:
		registry.record_germination({
			"species_id": "s%d" % i,
			"generation": i,
		}, "%d:0" % i)
	TestSupport.check(failed, registry.event_history().size() == 256,
		"event history capped")
	var saved_registry: Dictionary = registry.to_save_dict()
	var restored_registry := PlantLineageRegistry.new()
	restored_registry.from_save_dict(saved_registry)
	TestSupport.check(failed, restored_registry.event_history().size() == 256,
		"ledger roundtrip retains capped history")

	quit(TestSupport.report("smoke_plant_succession_ledger", failed))
