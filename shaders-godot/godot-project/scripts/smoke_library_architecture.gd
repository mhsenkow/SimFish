extends SceneTree

# PA-A04 — library first-wave architecture fills.
# RealSpeciesLibrary overlays enrich to the expected habit + phyllotaxis / repro pins
# for stem / crypt / epi / carpet / ribbon cohorts.

const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_library_architecture")
	var by: Dictionary = RealSpeciesLibrary.by_id()

	_assert_cohort(t, by, [
		"rotala_rotundifolia", "rotala_hra", "rotala_macrandra", "rotala_wallichii",
		"ludwigia_repens", "ludwigia_super_red", "ludwigia_rubin", "ludwigia_arcuata",
	], {
		"growth_habit": PlantGenome.HABIT_ERECT,
		"repro_mode": PlantGenome.REPRO_FRAGMENT,
	})
	_assert_phyllotaxis(t, by, {
		"rotala_rotundifolia": ["whorled", 3],
		"rotala_hra": ["whorled", 3],
		"rotala_macrandra": ["whorled", 4],
		"rotala_wallichii": ["whorled", 4],
		"ludwigia_repens": ["decussate", -1],
		"ludwigia_super_red": ["decussate", -1],
		"ludwigia_rubin": ["decussate", -1],
	})
	_assert_auxin(t, by, [
		"rotala_rotundifolia", "rotala_hra", "rotala_macrandra",
		"ludwigia_repens", "ludwigia_super_red", "ludwigia_rubin",
	], 0.45)

	_assert_cohort(t, by, [
		"crypt_wendtii_green", "crypt_wendtii_brown", "crypt_parva",
		"crypt_spiralis", "crypt_balansae", "crypt_flamingo",
	], {
		"growth_habit": PlantGenome.HABIT_ROSETTE,
	})
	for sid in [
		"crypt_wendtii_green", "crypt_wendtii_brown", "crypt_parva",
		"crypt_spiralis", "crypt_balansae", "crypt_flamingo",
	]:
		var e: Dictionary = _enrich_entry(by, sid)
		t.check(float(e.get("internode_len", 1.0)) <= 0.2,
			"%s internode_len ~0 (got %.3f)" % [sid, float(e.get("internode_len", 1.0))])
	_assert_phyllotaxis(t, by, {
		"crypt_spiralis": ["distichous", -1],
		"crypt_balansae": ["distichous", -1],
	})

	_assert_cohort(t, by, [
		"anubias_barteri", "anubias_nana", "anubias_petite", "anubias_coffeefolia",
		"anubias_stardust", "anubias_barteri_glabra", "anubias_nana_pinto",
	], {
		"growth_habit": PlantGenome.HABIT_EPIPHYTE,
		"repro_mode": PlantGenome.REPRO_RHIZOME,
	})
	_assert_cohort(t, by, [
		"buce_kedagang", "buce_brownie_ghost", "buce_wavy_green",
		"buce_theia", "buce_skeleton_king",
	], {
		"growth_habit": PlantGenome.HABIT_EPIPHYTE,
		"repro_mode": PlantGenome.REPRO_FRAGMENT,
	})

	_assert_cohort(t, by, [
		"monte_carlo", "hc_cuba", "dwarf_hairgrass", "glossostigma",
		"dwarf_sag", "marsilea", "pogostemon_helferi", "hydrocotyle_tripartita",
	], {
		"growth_habit": PlantGenome.HABIT_CARPET,
	})

	_assert_cohort(t, by, [
		"vallisneria_spiralis", "vallisneria_nana",
	], {
		"growth_habit": PlantGenome.HABIT_RIBBON,
	})
	_assert_phyllotaxis(t, by, {
		"vallisneria_spiralis": ["distichous", -1],
		"vallisneria_nana": ["distichous", -1],
	})

	# Alias round-trip: architecture-plan names collapse onto enrich enum.
	var stem_alias: Dictionary = PlantGenome.enrich({"growth_habit": "stem"})
	t.check(String(stem_alias.growth_habit) == PlantGenome.HABIT_ERECT,
		"stem alias → erect")
	var rhiz_alias: Dictionary = PlantGenome.enrich({"growth_habit": "rhizome"})
	t.check(String(rhiz_alias.growth_habit) == PlantGenome.HABIT_EPIPHYTE,
		"rhizome alias → epiphyte")

	quit(t.finish())


func _enrich_entry(by: Dictionary, sid: String) -> Dictionary:
	var entry: Dictionary = by.get(sid, {})
	var genome: Dictionary = (entry.get("genome", {}) as Dictionary).duplicate(true)
	genome["species_id"] = sid
	genome["category"] = String(entry.get("category", ""))
	return PlantGenome.enrich(genome)


func _assert_cohort(t: TestSupport.Suite, by: Dictionary, ids: Array, expect: Dictionary) -> void:
	for sid_v in ids:
		var sid: String = String(sid_v)
		t.check(by.has(sid), "library has %s" % sid)
		var e: Dictionary = _enrich_entry(by, sid)
		for k in expect.keys():
			t.check(String(e.get(k, "")) == String(expect[k]),
				"%s enrich %s == %s (got %s)" % [sid, k, expect[k], e.get(k, "")])


func _assert_phyllotaxis(t: TestSupport.Suite, by: Dictionary, expect: Dictionary) -> void:
	for sid_v in expect.keys():
		var sid: String = String(sid_v)
		var want: Array = expect[sid]
		var e: Dictionary = _enrich_entry(by, sid)
		t.check(String(e.get("phyllotaxis", "")) == String(want[0]),
			"%s phyllotaxis pin %s (got %s)" % [sid, want[0], e.get("phyllotaxis", "")])
		if int(want[1]) > 0:
			t.equals(int(e.get("whorl_count", 0)), int(want[1]),
				"%s whorl_count pin" % sid)


func _assert_auxin(t: TestSupport.Suite, by: Dictionary, ids: Array, min_dominance: float) -> void:
	for sid_v in ids:
		var sid: String = String(sid_v)
		var e: Dictionary = _enrich_entry(by, sid)
		t.check(float(e.get("auxin_dominance", 0.0)) >= min_dominance,
			"%s auxin_dominance >= %.2f (got %.2f)" % [
				sid, min_dominance, float(e.get("auxin_dominance", 0.0))])
