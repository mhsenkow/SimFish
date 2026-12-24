extends SceneTree

# BEAUTY_2000 1518 / 1520 — a cichlid pit keeps a raised rim, and the named
# relief presets actually change the bed.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_substrate_bed")
	var grid := TerrainVoxelGrid.new()
	grid.configure(4.0, 4.0, 1.6, 4.0, 4.0, 0.0)
	var ok := func(_x: float, _y: float, _z: float, _m: float) -> bool:
		return true
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	grid.populate_initial(ok, TerrainVoxelGrid.CellMaterial.AQUASOIL, rng, "box", {})
	var front_z: float = -grid.half_d * 0.82
	var back_z: float = grid.half_d * 0.82
	var flat_front: float = grid.surface_y_at(0.0, front_z)
	var flat_back: float = grid.surface_y_at(0.0, back_z)
	t.approx(flat_front, flat_back, "populate_initial bed is flat", 0.06)
	grid.apply_back_high_grade(0.35, TerrainVoxelGrid.CellMaterial.AQUASOIL, 2, ok)
	grid.settle_gravity(ok)
	t.check(
		grid.surface_y_at(0.0, back_z) > grid.surface_y_at(0.0, front_z) + 0.12,
		"back-high grade lifts the rear above the front glass")

	var before: float = grid.surface_y_at(0.0, 0.0)
	t.check(grid.dig_pit(0.0, 0.0, 2), "pit edits the bed")
	var center: float = grid.surface_y_at(0.0, 0.0)
	var rim: float = grid.surface_y_at(1.4, 0.0)
	t.check(center < before - 0.2, "pit centre is lower")
	t.check(rim > center + 0.2, "pit rim stands above the centre")

	var hill_before: float = grid.surface_y_at(-2.4, 0.0)
	grid.apply_relief_preset("hill", -2.4, 0.0, 2, TerrainVoxelGrid.CellMaterial.SAND, ok)
	t.check(grid.surface_y_at(-2.4, 0.0) > hill_before, "hill preset raises the centre")

	var terrace_front: float = grid.surface_y_at(2.4, -1.6)
	grid.apply_relief_preset("terrace", 2.4, 0.0, 2, TerrainVoxelGrid.CellMaterial.AQUASOIL, ok)
	t.check(grid.surface_y_at(2.4, 1.6) > terrace_front, "terrace steps upward")

	var island_before: float = grid.surface_y_at(0.0, 2.4)
	grid.apply_relief_preset("island", 0.0, 2.4, 2, TerrainVoxelGrid.CellMaterial.SAND, ok)
	t.check(grid.surface_y_at(0.0, 2.4) > island_before, "island preset raises a mound")

	# On its own flat bed: beside the terrace and the island, the valley was dug
	# into a slope and the "rim" was whatever they had left there.
	var flat := TerrainVoxelGrid.new()
	flat.configure(4.0, 4.0, 1.6, 4.0, 4.0, 0.0)
	flat.populate_initial(ok, TerrainVoxelGrid.CellMaterial.AQUASOIL, rng, "box", {})
	var bed: float = flat.surface_y_at(0.0, 0.0)
	flat.apply_relief_preset("valley", 0.0, 0.0, 2, TerrainVoxelGrid.CellMaterial.AQUASOIL, ok)
	t.check(flat.surface_y_at(0.0, 0.0) < bed, "valley preset lowers the centre")
	t.check(flat.surface_y_at(1.4, 0.0) > bed, "valley preset keeps a rim")
	quit(t.finish())
