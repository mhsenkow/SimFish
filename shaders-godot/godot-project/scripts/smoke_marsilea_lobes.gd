extends SceneTree

# I08.1 / I08.2 / swarm I28 — Marsilea leaflet count + heterophylly genes.
# Pins: four_leaf(lobes=1..4) template sizes; submerged 1–2 vs emersed 4;
# library genome fields; canopy lobe swap without leaf_form string change.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")

const RAMP: Array = [
	Color8(28, 48, 24), Color8(40, 70, 32), Color8(56, 96, 44),
	Color8(74, 122, 56), Color8(96, 148, 68), Color8(122, 174, 84),
]


func _initialize() -> void:
	await process_frame
	var suite := TestSupport.Suite.new("smoke_marsilea_lobes")

	# Template voxel count = 1 petiole + N leaflets.
	for lobes in range(1, 5):
		LeafShapes.reset_template_cache()
		var tpl: Array = LeafShapes.get_leaf_template("four_leaf", {"lobes": lobes})
		suite.check(tpl.size() == 1 + lobes,
			"four_leaf lobes=%d → %d voxels (got %d)" % [lobes, 1 + lobes, tpl.size()])
		var again: Array = LeafShapes.get_leaf_template("four_leaf", {"lobes": lobes})
		suite.check(tpl == again, "lobes=%d cache hit returns same Array" % lobes)
	# Distinct lobe counts key distinct cache entries.
	LeafShapes.reset_template_cache()
	for lobes in range(1, 5):
		LeafShapes.get_leaf_template("four_leaf", {"lobes": lobes})
	suite.check(int(LeafShapes.template_cache_stats().size) == 4,
		"each lobe count keys its own template")

	var norm: Dictionary = LeafShapes.normalize_template_params(
		"four_leaf", {"lobes": 99})
	suite.check(int(norm.lobes) == LeafShapes.TEMPLATE_MAX_LOBES,
		"absurd lobes clamp to %d" % LeafShapes.TEMPLATE_MAX_LOBES)

	# Library genome carries heterophylly leaflet genes.
	var entry: Dictionary = {}
	for e in RealSpeciesLibrary.entries():
		if String(e.get("id", "")) == "marsilea":
			entry = e
			break
	suite.check(not entry.is_empty(), "marsilea catalog entry exists")
	var g: Dictionary = entry.get("genome", {})
	suite.check(String(g.get("leaf_form", "")) == "four_leaf", "marsilea leaf_form")
	suite.check(int(g.get("leaflet_count", 0)) >= 1 and int(g.get("leaflet_count", 0)) <= 2,
		"marsilea submerged leaflet_count is 1–2")
	suite.check(int(g.get("emersed_leaflet_count", 0)) == 4,
		"marsilea emersed_leaflet_count is 4")
	suite.check(int(g.get("juvenile_leaflet_count", 0)) == 1,
		"marsilea juvenile_leaflet_count is 1")

	var host := Node3D.new()
	root.add_child(host)

	# Submerged low light → 1 lobe; high light → 2.
	var sub_lo: Plant = PlantScript.new()
	host.add_child(sub_lo)
	sub_lo.init(1, {
		"species_id": "marsilea",
		"leaf_form": "four_leaf",
		"leaflet_count": 2,
		"juvenile_leaflet_count": 1,
		"emersed_leaflet_count": 4,
		"emersed_leaf_form": "four_leaf",
		"max_height": 2,
		"is_carpet": true,
	})
	sub_lo._light_avg = 0.20
	suite.check(sub_lo._effective_leaflet_count() == 1,
		"low light submerged → 1 lobe")
	sub_lo._light_avg = 0.70
	suite.check(sub_lo._effective_leaflet_count() == 2,
		"high light submerged → 2 lobes")

	# Canopy heterophylly swaps lobe count even when form string is unchanged.
	var emer: Plant = PlantScript.new()
	host.add_child(emer)
	emer.init(1, {
		"species_id": "marsilea",
		"leaf_form": "four_leaf",
		"leaflet_count": 2,
		"emersed_leaflet_count": 4,
		"emersed_leaf_form": "four_leaf",
		"max_height": 2,
		"is_carpet": true,
	})
	emer._light_avg = 0.55
	suite.check(emer.leaflet_count == 2, "pre-canopy leaflet_count stays 2")
	emer._enter_canopy()
	suite.check(emer._heterophylly_applied, "canopy applies Marsilea heterophylly")
	suite.check(emer.leaflet_count == 4, "canopy sets leaflet_count to 4")
	suite.check(emer.leaf_form == "four_leaf", "leaf_form stays four_leaf")
	suite.check(emer._effective_leaflet_count() == 4, "emersed effective lobes = 4")

	# Build path uses lobe param (silhouette size).
	LeafShapes.reset_template_cache()
	var built: Array = LeafShapes.build_four_leaf(RAMP, 0.2, {}, 1)
	suite.check(built.size() == 2, "build_four_leaf(lobes=1) → petiole+blade")
	built = LeafShapes.build_four_leaf(RAMP, 0.2, {}, 4)
	suite.check(built.size() == 5, "build_four_leaf(lobes=4) → petiole+4 leaflets")

	# Genome round-trip keeps leaflet genes.
	var snap: Dictionary = PlantGenome.from_plant(emer)
	suite.check(int(snap.get("emersed_leaflet_count", 0)) == 4,
		"from_plant keeps emersed_leaflet_count")
	var clone: Plant = PlantScript.new()
	host.add_child(clone)
	PlantGenome.apply_to_plant(clone, snap)
	suite.check(clone.emersed_leaflet_count == 4
			and clone.leaflet_count == 4,
		"apply_to_plant restores leaflet genes")

	quit(suite.finish())
