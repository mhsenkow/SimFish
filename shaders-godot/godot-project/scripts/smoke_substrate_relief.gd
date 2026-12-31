extends SceneTree

# VISUAL_TRUTH_500 #175 — scenario slope plans + default substrate grading.


func _initialize() -> void:
	var t := TestSupport.Suite.new("smoke_substrate_relief")
	t.check(ScenarioPicker.SCENARIOS.size() == 46, "46 scenario templates")
	for sc: Dictionary in ScenarioPicker.SCENARIOS:
		var scenario_id: String = String(sc.get("id", ""))
		var relief_v: Variant = sc.get("terrain_relief", null)
		t.check(relief_v is Dictionary, "%s terrain_relief dict" % scenario_id)
		if relief_v is Dictionary:
			var relief: Dictionary = relief_v as Dictionary
			var plan: String = String(relief.get("slope_plan", ""))
			t.check(plan in ScenarioPicker.SLOPE_PLAN_IDS,
				"%s slope_plan %s valid" % [scenario_id, plan])
			t.check(
				ScenarioPicker.terrain_slope_plan_for(scenario_id) == plan,
				"%s terrain_slope_plan_for matches authored plan" % scenario_id)
			for meta_key: String in ScenarioPicker.TERRAIN_BIOTOPE_KEYS:
				t.check(relief.has(meta_key), "%s terrain_relief has %s (#170)" % [scenario_id, meta_key])
			var profile_key: String = String(relief.get("substrate_profile", ""))
			t.check(TankConfig.SUBSTRATE_PROFILES.has(profile_key),
				"%s substrate_profile %s known (#170)" % [scenario_id, profile_key])
			var cfg_sub: String = String(sc.get("config", {}).get("substrate_type", ""))
			t.check(profile_key == cfg_sub,
				"%s substrate_profile matches config substrate_type (#170)" % scenario_id)
			var preset_mode: String = String(relief.get("relief_preset", ""))
			t.check(preset_mode in ScenarioPicker.RELIEF_PRESET_IDS,
				"%s relief_preset %s valid (#170)" % [scenario_id, preset_mode])
			if plan == "island":
				t.check(preset_mode == "island",
					"%s island slope_plan uses island relief_preset (#170)" % scenario_id)
			t.check(relief.get("leaf_litter") is bool,
				"%s leaf_litter bool (#170)" % scenario_id)
			t.check(relief.get("pebble_scatter") is bool,
				"%s pebble_scatter bool (#170)" % scenario_id)
			t.check(
				ScenarioPicker.terrain_substrate_profile_for(scenario_id) == profile_key,
				"%s terrain_substrate_profile_for (#170)" % scenario_id)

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

	var island := TerrainVoxelGrid.new()
	island.configure(4.0, 4.0, 4.0, 4.0, 4.0, 0.0)
	var island_rng := RandomNumberGenerator.new()
	island_rng.seed = 19
	var sand_mat: int = TerrainVoxelGrid.CellMaterial.SAND
	island.populate_initial(sculpt_ok, sand_mat, island_rng, "box", {})
	island.apply_relief_preset("island", 0.0, 0.0, 3, sand_mat, sculpt_ok)
	island.settle_gravity(sculpt_ok)
	var mound_y: float = island.surface_y_at(0.0, 0.0)
	t.check(mound_y > island.surface_y_at(0.0, -island.half_d * 0.72) + 0.12,
		"#158 island mound rises above front glass edge")
	_check_island_cardinal_slope(island, t, "front", false, -island.half_d * 0.72, 0.0, 0.0)
	_check_island_cardinal_slope(island, t, "back", false, island.half_d * 0.72, 0.0, 0.0)
	_check_island_cardinal_slope(island, t, "left", true, -island.half_w * 0.72, 0.0, 0.0)
	_check_island_cardinal_slope(island, t, "right", true, island.half_w * 0.72, 0.0, 0.0)

	# A brush hanging over the glass must add one layer per pass at the edge too.
	var rim := TerrainVoxelGrid.new()
	rim.configure(4.0, 4.0, 4.0, 4.0, 4.0, 0.0)
	rim.populate_initial(sculpt_ok, sand_mat, island_rng, "box", {})
	var rim_x: float = -rim.half_w * 0.98
	var rim_before: float = rim.surface_y_at(rim_x, 0.0)
	rim.place_brush(rim_x, 0.0, 5, sand_mat, sculpt_ok)
	rim.place_brush(rim_x, 0.0, 5, sand_mat, sculpt_ok)
	var rim_rise: float = rim.surface_y_at(rim_x, 0.0) - rim_before
	t.in_range(rim_rise, 0.1, TerrainVoxelGrid.CELL_SIZE * 2.05,
		"edge brush does not pile up against the glass")

	var cliff := TerrainVoxelGrid.new()
	cliff.configure(4.0, 4.0, 4.0, 4.0, 4.0, 0.0)
	cliff.populate_initial(sculpt_ok, sand_mat, island_rng, "box", {})
	cliff.apply_relief_preset("terrace", 0.0, 0.0, 4, sand_mat, sculpt_ok)
	var trickles: Array[Dictionary] = cliff.tick_angle_of_repose(1.0, sculpt_ok)
	t.check(trickles.size() > 0, "#172 tick_angle_of_repose emits trickle events")
	if not trickles.is_empty():
		var ev: Dictionary = trickles[0]
		t.has_keys(ev, ["from_pos", "to_pos", "mat"], "#172 trickle event keys")
	for _relax in 20:
		cliff.tick_angle_of_repose(1.0, sculpt_ok)
	t.check(cliff.surface_y_at(0.0, 0.0) >= 0.0, "#172 repose keeps bed valid")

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


func _check_island_cardinal_slope(grid: TerrainVoxelGrid, t: TestSupport.Suite,
		label: String, along_x: bool, edge: float, center: float, fixed: float) -> void:
	var edge_y: float
	var peak_y: float
	if along_x:
		edge_y = grid.surface_y_at(edge, fixed)
		peak_y = grid.surface_y_at(center, fixed)
	else:
		edge_y = grid.surface_y_at(fixed, edge)
		peak_y = grid.surface_y_at(fixed, center)
	t.check(peak_y > edge_y + 0.10,
		"#158 %s uphill: mound above rim (%.2f > %.2f)" % [label, peak_y, edge_y])
	var steps: int = 5
	var prev_y: float = edge_y
	var slip: float = TerrainVoxelGrid.CELL_SIZE * 1.05
	for step_i in range(1, steps + 1):
		var t_lin: float = float(step_i) / float(steps)
		var sample_y: float
		if along_x:
			var at_x: float = lerpf(edge, center, t_lin)
			sample_y = grid.surface_y_at(at_x, fixed)
		else:
			var at_z: float = lerpf(edge, center, t_lin)
			sample_y = grid.surface_y_at(fixed, at_z)
		t.check(sample_y >= prev_y - slip,
			"#158 %s slope readable step %d" % [label, step_i])
		prev_y = sample_y