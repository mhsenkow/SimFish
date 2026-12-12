extends SceneTree

# PA-C04 / Packet 16 — Rotala/Ludwigia emersed data + crypt heart recovery.

const PlantScript := preload("res://scripts/plant.gd")
const RealSpeciesLibrary := preload("res://scripts/real_species_library.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_heterophylly_species")
	var by: Dictionary = RealSpeciesLibrary.by_id()

	_assert_emersed(t, by, "rotala_rotundifolia", "round")
	_assert_emersed(t, by, "rotala_hra", "round")
	_assert_emersed(t, by, "rotala_macrandra", "spade")
	_assert_emersed(t, by, "ludwigia_repens", "spade")
	_assert_emersed(t, by, "ludwigia_super_red", "round")
	_assert_emersed(t, by, "ludwigia_rubin", "spade")
	_assert_emersed(t, by, "ludwigia_arcuata", "feathery")
	_assert_emersed(t, by, "rotala_wallichii", "lance")

	var rot: Dictionary = by.get("rotala_rotundifolia", {})
	var rot_g: Dictionary = (rot.get("genome", {}) as Dictionary).duplicate(true)
	rot_g["species_id"] = "rotala_rotundifolia"
	t.check(String(rot_g.get("juvenile_leaf_form", "")) == "needle",
		"rotala_rotundifolia juvenile needle")
	t.check(int(rot_g.get("heteroblasty_node", 0)) >= 2,
		"rotala_rotundifolia heteroblasty_node set")

	var p: Plant = PlantScript.new()
	root.add_child(p)
	p.init(4, rot_g)
	t.check(p.emersed_leaf_form == "round", "init keeps Rotala emersed round")
	t.check(p._submersed_leaf_form == "lance", "submersed cache stays lance")
	p._enter_canopy()
	t.check(p._heterophylly_applied, "canopy applies heterophylly")
	t.check(p.leaf_form == "round", "canopy swaps Rotala to round")
	t.check(p.leaf_thickness > 0.5, "emersed thickness bump applied")
	p.queue_free()

	var crypt_e: Dictionary = by.get("crypt_wendtii_green", {})
	var crypt_g: Dictionary = (crypt_e.get("genome", {}) as Dictionary).duplicate(true)
	crypt_g["species_id"] = "crypt_wendtii_green"
	var c: Plant = PlantScript.new()
	root.add_child(c)
	crypt_g["melt_susceptibility"] = 0.0  # skip transplant melt so growth can run
	c.init(3, crypt_g)
	c._melt_active = false
	c._heteroblasty_adult = true
	c.leaf_form = String(crypt_g.get("adult_leaf_form", "lance"))
	c._arm_crypt_heart_recovery()
	t.check(c._recovery_leaves_remaining == 3, "crypt recovery leaf count armed")
	t.check(c._recovery_leaf_form in ["oval", "round", "cordate", "spade"],
		"crypt recovery form is ovate/heart (%s)" % c._recovery_leaf_form)
	var before: String = c.leaf_form
	var grew: bool = c._grow_one()
	t.check(grew, "crypt grew during recovery flush")
	t.check(c._recovery_leaves_remaining == 2, "recovery decrements after growth")
	t.check(c.leaf_form == before, "base leaf_form restored after recovery bake")
	# Stem plant must not arm crypt recovery.
	var stem: Plant = PlantScript.new()
	root.add_child(stem)
	stem.init(3, {"leaf_form": "lance", "species_id": "rotala_rotundifolia",
		"melt_susceptibility": 0.0})
	stem._arm_crypt_heart_recovery()
	t.check(stem._recovery_leaves_remaining == 0, "non-crypt trim skips heart recovery")
	stem.queue_free()
	c.queue_free()

	print("SMOKE_HETEROPHYLLY_SPECIES_OK")
	quit(t.finish())


func _assert_emersed(t: TestSupport.Suite, by: Dictionary, sid: String, expect: String) -> void:
	var entry: Dictionary = by.get(sid, {})
	t.check(not entry.is_empty(), "%s present in library" % sid)
	var genome: Dictionary = entry.get("genome", {})
	t.check(String(genome.get("emersed_leaf_form", "")) == expect,
		"%s emersed_leaf_form == %s" % [sid, expect])
