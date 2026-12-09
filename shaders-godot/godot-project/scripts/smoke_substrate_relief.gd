extends SceneTree

# VISUAL_TRUTH_500 #175 — scenario slope plans + default substrate grading.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_substrate_relief")
	t.check(ScenarioPicker.SCENARIOS.size() == 18, "18 scenario templates")
	for sc: Dictionary in ScenarioPicker.SCENARIOS:
		var scenario_id: String = String(sc.get("id", ""))
		var relief_v: Variant = sc.get("terrain_relief", null)
		t.check(relief_v is Dictionary, "%s terrain_relief dict" % scenario_id)
		if relief_v is Dictionary:
			var plan: String = String((relief_v as Dictionary).get("slope_plan", ""))
			t.check(plan in ScenarioPicker.SLOPE_PLAN_IDS,
				"%s slope_plan %s valid" % [scenario_id, plan])
			t.check(
				ScenarioPicker.terrain_slope_plan_for(scenario_id) == plan,
				"%s terrain_slope_plan_for matches authored plan" % scenario_id)

	var grid := TerrainVoxelGrid.new()
	grid.configure(4.0, 4.0, 4.0, 4.0, 4.0, 0.0)
	var sculpt_ok := func(_x: float, _y: float, _z: float, _m: float) -> bool:
		return true
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var aquasoil: int = TerrainVoxelGrid.CellMaterial.AQUASOIL
	grid.populate_initial(sculpt_ok, aquasoil, rng, "box", {})
	var front_z: float = -grid.half_d * 0.82
	var back_z: float = grid.half_d * 0.82
	var flat_front: float = grid.surface_y_at(0.0, front_z)
	var flat_back: float = grid.surface_y_at(0.0, back_z)
	t.approx(flat_front, flat_back, "populate_initial default bed is flat", 0.06)

	grid.apply_back_high_grade(0.35, aquasoil, 2, sculpt_ok)
	grid.settle_gravity(sculpt_ok)
	var graded_front: float = grid.surface_y_at(0.0, front_z)
	var graded_back: float = grid.surface_y_at(0.0, back_z)
	t.check(graded_back > graded_front + 0.10,
		"#017/#165 back-high grade lifts rear above front glass")
	t.check(absf(graded_back - graded_front) > 0.12, "default graded bed is not flat")

	var max_step: float = 0.0
	for cx in grid.cols:
		for cz in grid.depths:
			var wx: float = grid.cell_center(cx, 0, cz).x
			var wz: float = grid.cell_center(cx, 0, cz).z
			var y0: float = grid.surface_y_at(wx, wz)
			var yx: float = grid.surface_y_at(wx + TerrainVoxelGrid.CELL_SIZE, wz)
			var yz: float = grid.surface_y_at(wx, wz + TerrainVoxelGrid.CELL_SIZE)
			max_step = maxf(max_step, maxf(absf(yx - y0), absf(yz - y0)))
	var repose_cap: float = TerrainVoxelGrid.CELL_SIZE * 1.05
	t.check(max_step <= repose_cap + 0.001,
		"#172 slope step bounded (max %.3f)" % max_step)

	for profile_key: String in TankConfig.SUBSTRATE_PROFILES.keys():
		var profile: Dictionary = TankConfig.SUBSTRATE_PROFILES[profile_key]
		var bed_top: float = 1.75
		var strata: Dictionary = TankFidelityRuntime.strata_from_profile(
			profile, 0.0, bed_top, 6.0, 0.4)
		t.check(float(strata.get("bed_top_y", 0.0)) >= bed_top * 0.85,
			"%s strata bed_top_y matches terrain height (#166)" % profile_key)
		var cap_frac: float = float(strata.get("cap_fraction", 0.0))
		t.in_range(cap_frac, 0.0, 1.0, "%s cap_fraction sane" % profile_key)

	quit(t.finish())