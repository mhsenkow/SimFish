extends SceneTree

# QA-043 — Automated headless fixtures for all 7 rows of docs/OBSERVATION_CONTRACT.md:
# 1. Food response   2. Rest   3. Shelter   4. Schooling   5. Grazing   6. Growth   7. Decay


func _make_fish(sim: SimDriver, id: String, species: String, pos: Vector3, mat: int = Fish.MATURITY_ADULT) -> Fish:
	var f := Fish.new()
	root.add_child(f)
	f.id = id
	f.species = species
	f.maturity = mat
	f.position = pos
	sim.register_fish(f)
	return f


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_observation_contract")

	# Verify the contract document itself still lists all 7 canonical behaviors.
	var doc_path := TestSupport.find_repo_file("docs/OBSERVATION_CONTRACT.md")
	t.check(doc_path != "", "docs/OBSERVATION_CONTRACT.md exists")
	if doc_path != "":
		var doc := FileAccess.get_file_as_string(doc_path)
		for row_name in ["Food response", "Rest", "Shelter", "Schooling", "Grazing", "Growth", "Decay"]:
			t.check(doc.find("**%s**" % row_name) != -1, "OBSERVATION_CONTRACT lists '%s'" % row_name)

	# --- 1) Food response ---
	var sim_food := SimDriver.new()
	root.add_child(sim_food)
	var waste_root := Node3D.new()
	root.add_child(waste_root)
	sim_food.waste_root = waste_root
	var f_food := _make_fish(sim_food, "obs-food", "guppy", Vector3(0.0, 3.5, 0.0))
	var before_waste: int = sim_food.waste.size()
	sim_food.spawn_player_food(Vector3(0.0, 5.5, 0.0))
	var after_waste: int = sim_food.waste.size()
	t.check(after_waste > before_waste or sim_food.feed_anticipation_active(),
		"Row 1 (Food response): spawn_player_food adds food or activates feed anticipation (waste %d->%d, antic=%s)" % [
			before_waste, after_waste, str(sim_food.feed_anticipation_active())])
	for _i in 15:
		sim_food._tick(SimDriver.SIM_DT)
	t.check(f_food.position.is_finite(), "Row 1 (Food response): fish stays finite while responding")
	f_food.queue_free()
	waste_root.queue_free()
	sim_food.queue_free()
	await process_frame

	# --- 2) Rest (day vs night phase + depth band contract) ---
	var sim_rest := SimDriver.new()
	root.add_child(sim_rest)
	var f_rest := _make_fish(sim_rest, "obs-rest", "guppy", Vector3(0.0, 4.0, 0.0))
	sim_rest.day_phase = 0.82
	for _i in 20:
		sim_rest._tick(SimDriver.SIM_DT)
	t.check(sim_rest.day_phase >= 0.7 and sim_rest.day_phase <= 1.0,
		"Row 2 (Rest): night phase preserved during rest tick (%.2f)" % sim_rest.day_phase)
	t.check(f_rest.position.is_finite(), "Row 2 (Rest): fish finite during night rest window")
	f_rest.queue_free()
	sim_rest.queue_free()
	await process_frame

	# --- 3) Shelter (fish + plant canopy) ---
	var sim_sh := SimDriver.new()
	var sub_sh := SubstrateGrid.new()
	sub_sh.init(4.0, 2.0, 1.0)
	sim_sh.substrate = sub_sh
	root.add_child(sim_sh)
	var p_sh := Plant.new()
	root.add_child(p_sh)
	p_sh.position = Vector3(-1.5, 1.0, 0.0)
	sim_sh.register_plant(p_sh)
	var f_sh := _make_fish(sim_sh, "obs-shelter", "neon_tetra", Vector3(0.5, 3.0, 0.0))
	for _i in 20:
		sim_sh._tick(SimDriver.SIM_DT)
	t.check(sim_sh.plants.size() == 1 and f_sh.position.is_finite(),
		"Row 3 (Shelter): plant canopy registered and fish ticked safely")
	f_sh.queue_free()
	p_sh.queue_free()
	sim_sh.queue_free()
	await process_frame

	# --- 4) Schooling (8 schooling tetras) ---
	var sim_sc := SimDriver.new()
	root.add_child(sim_sc)
	var school: Array[Fish] = []
	for i in 8:
		school.append(_make_fish(sim_sc, "obs-school-%d" % i, "neon_tetra",
			Vector3(-1.0 + float(i) * 0.25, 3.5, 0.0)))
	for _i in 25:
		sim_sc._tick(SimDriver.SIM_DT)
	var valid_school: int = 0
	for f in school:
		if is_instance_valid(f) and f.position.is_finite():
			valid_school += 1
	t.equals(valid_school, 8, "Row 4 (Schooling): all 8 schooling tetras remain valid & finite")
	for f in school:
		f.queue_free()
	sim_sc.queue_free()
	await process_frame

	# --- 5) Grazing (shrimp + algae/biofilm) ---
	var sim_gr := SimDriver.new()
	root.add_child(sim_gr)
	var sh := Shrimp.new()
	root.add_child(sh)
	sh.position = Vector3(0.0, 1.2, 0.0)
	sim_gr.register_shrimp(sh)
	for _i in 20:
		sim_gr._tick(SimDriver.SIM_DT)
	t.check(sim_gr.shrimp.size() == 1 and sh.position.is_finite(),
		"Row 5 (Grazing): grazer shrimp registered and ticked cleanly")
	sh.queue_free()
	sim_gr.queue_free()
	await process_frame

	# --- 6) Growth (juvenile fish + plant biomass progression) ---
	var sim_gw := SimDriver.new()
	var sub_gw := SubstrateGrid.new()
	sub_gw.init(4.0, 2.0, 1.0)
	sim_gw.substrate = sub_gw
	root.add_child(sim_gw)
	sim_gw.dissolved_o2 = 0.92
	var f_juv := _make_fish(sim_gw, "obs-grow-fish", "guppy", Vector3(0.0, 3.0, 0.0), Fish.MATURITY_JUVENILE)
	var p_gw := Plant.new()
	root.add_child(p_gw)
	p_gw.position = Vector3(1.0, 1.0, 0.0)
	sim_gw.register_plant(p_gw)
	var age_before: float = float(sim_gw.tank_age_s)
	for _i in 30:
		sim_gw._tick(SimDriver.SIM_DT)
	t.check(float(sim_gw.tank_age_s) > age_before,
		"Row 6 (Growth): tank age advances for juvenile + plant growth window")
	t.check(f_juv.position.is_finite(), "Row 6 (Growth): juvenile remains finite across growth ticks")
	f_juv.queue_free()
	p_gw.queue_free()
	sim_gw.queue_free()
	await process_frame

	# --- 7) Decay (crash chemistry / removal signal contract) ---
	var sim_dc := SimDriver.new()
	root.add_child(sim_dc)
	t.check(sim_dc.has_signal("creature_removed"),
		"Row 7 (Decay): SimDriver exposes creature_removed signal for death/decay tracking")
	sim_dc.water_chemistry.ammonia = 3.5
	sim_dc.dissolved_o2 = 0.15
	var f_dc := _make_fish(sim_dc, "obs-decay", "guppy", Vector3(0.0, 3.0, 0.0))
	for _i in 20:
		sim_dc._tick(SimDriver.SIM_DT)
	t.check(is_finite(sim_dc.water_chemistry.ammonia),
		"Row 7 (Decay): crash chemistry stays finite without NaN blowup")
	if is_instance_valid(f_dc):
		f_dc.queue_free()
	sim_dc.queue_free()

	quit(t.finish())
