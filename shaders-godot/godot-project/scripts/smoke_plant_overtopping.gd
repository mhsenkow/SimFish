extends SceneTree

# PA-C03 / NATURALISM #16/#12 — overtopping race + branch_prob bushiness.
# Shade from a taller neighbor stretches internodes and thins leaf slots;
# nutrients raise laterals via genome branch_prob. Soft-min rate path
# (Cause B) stays shade-once via f_light — no growth_nutrient double-tax.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_overtopping")
	var host := Node3D.new()
	host.name = "OvertopHost"
	root.add_child(host)

	_check_overtop_stretch(t, host)
	_check_slot_thinning(t, host)
	_check_branch_prob_drive(t)
	_check_cause_b_untouched(t, host)

	host.queue_free()
	print("SMOKE_PLANT_OVERTOPPING_OK")
	quit(t.finish())


func _make(host: Node3D, overrides: Dictionary = {}) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	var cfg: Dictionary = {
		"leaf_form": "lance",
		"whorled_leaves": true,
		"whorl_count": 4,
		"max_height": 16,
		"growth_rate": 0.22,
		"asymmetry_seed": 4242,
		"internode_len": 1.0,
		"branch_prob": 0.0,
	}
	for k in overrides.keys():
		cfg[k] = overrides[k]
	p.init(2, cfg)
	return p


func _check_overtop_stretch(t: TestSupport.Suite, host: Node3D) -> void:
	var open: Plant = _make(host, {"internode_len": 1.0})
	open._shade_mult = 1.0
	t.approx(open._overtop_shade_factor(), 0.0, "open canopy → no overtop factor")
	t.approx(open._overtop_internode_delta(), 0.0, "open canopy → no stretch delta")

	var shaded: Plant = _make(host, {"internode_len": 1.0})
	shaded._shade_mult = Plant.SHADE_PENALTY
	t.approx(shaded._overtop_shade_factor(), 1.0, "SHADE_PENALTY maps to full overtop")
	var base_delta: float = shaded._overtop_internode_delta()
	t.check(base_delta > 0.0, "overtop stretch is positive (got %.5f)" % base_delta)

	var long_gene: Plant = _make(host, {"internode_len": 2.0})
	long_gene._shade_mult = Plant.SHADE_PENALTY
	t.check(long_gene._overtop_internode_delta() > base_delta * 1.4,
		"internode_len scales overtop stretch")

	# Placement accumulates the race into extension Y without taxing rate.
	var before_y: float = shaded._internode_extension_y
	shaded._light_avg = 0.6
	shaded.etiolation_sensitivity = 0.0
	var grew: bool = shaded._grow_one()
	t.check(grew, "shaded stem can still grow a node")
	t.check(shaded._internode_extension_y > before_y,
		"overtopping raises _internode_extension_y (%.4f → %.4f)" % [
			before_y, shaded._internode_extension_y])

	open.queue_free()
	shaded.queue_free()
	long_gene.queue_free()


func _check_slot_thinning(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {"whorl_count": 4})
	p._shade_mult = 1.0
	var open_slots: int = p._stem_leaf_slot_count(0.5)
	t.check(open_slots >= 4, "open 4-whorl keeps dense slots (got %d)" % open_slots)

	p._shade_mult = Plant.SHADE_PENALTY
	var race_slots: int = p._stem_leaf_slot_count(0.5)
	t.check(race_slots < open_slots,
		"overtop thins leaf slots (%d → %d)" % [open_slots, race_slots])
	t.check(race_slots >= 1, "slot count never drops below 1")

	# Spiral / alternate stays at 1 — nothing to thin.
	var spiral: Plant = _make(host, {
		"whorled_leaves": false, "leaf_form": "lance", "phyllotaxis": "spiral"})
	spiral._shade_mult = Plant.SHADE_PENALTY
	t.equals(spiral._stem_leaf_slot_count(0.5), 1,
		"spiral under overtop stays single-slot")

	p.queue_free()
	spiral.queue_free()


func _check_branch_prob_drive(t: TestSupport.Suite) -> void:
	# Default branch_prob=0 is zero-effect on the nutrient cue.
	var plain := PlantScript.new()
	plain.branch_prob = 0.0
	t.approx(plain._branch_nutrient_drive(0.8), 0.8,
		"branch_prob 0 leaves nutrient drive unchanged")

	plain.branch_prob = 0.8
	var boosted: float = plain._branch_nutrient_drive(0.8)
	t.check(boosted > 0.8, "fed + branch_prob raises lateral nutrient drive")
	t.check(boosted <= 1.0, "drive stays clamped to 1")

	# Lean water: luxury bushiness stays quiet.
	t.approx(plain._branch_nutrient_drive(0.1),
		clampf(0.1 + 0.8 * 0.1 * 0.5, 0.0, 1.0),
		"lean nutrients barely unlock branch_prob")
	plain.free()


func _check_cause_b_untouched(t: TestSupport.Suite, host: Node3D) -> void:
	# Architecture plasticity must not reintroduce pre-softmin shade tax.
	var p: Plant = _make(host)
	p._light_avg = 0.55
	p._shade_mult = Plant.SHADE_PENALTY
	p._floater_shade_melt_t = 0.0
	p._starch = 0.55
	p.health = 0.85
	var clean: Dictionary = p._compute_growth_rate(1.0, 1.0, null)
	t.check(is_equal_approx(float(clean.get("nutrient_mult", -1.0)), 1.0),
		"overtopping leaves growth_nutrient clean (Cause B)")
	t.check(float(clean.get("f_light", 1.0)) < 0.95,
		"shade still limits once via f_light")
	var taxed: Dictionary = p._compute_growth_rate(Plant.SHADE_PENALTY, 1.0, null)
	t.check(float(clean.get("effective_rate", 0.0)) > float(taxed.get("effective_rate", 0.0)),
		"pre-softmin shade on nutrient would still double-tax if reintroduced")
	p.queue_free()
