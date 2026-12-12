extends SceneTree

# PA-A07 / Cause B: growth is one soft-min Liebig pass — dawn > night, and
# pre-softmin shade/CO₂ taxes must not stack into f_nutrient.

const PlantScript := preload("res://scripts/plant.gd")


class _Co2Stub:
	extends Node
	var co2: float = 0.45

	func dissolved_co2_level() -> float:
		return co2


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_liebig_cause_b")

	var p: Plant = PlantScript.new()
	root.add_child(p)
	p.init(2, {
		"max_height": 10,
		"growth_rate": 0.22,
		"co2_demand": 0.55,
		"growth_curve_acceleration": 0.0,
	})
	p.health = 0.85
	p._starch = 0.55
	p._shade_mult = 1.0
	p._floater_shade_melt_t = 0.0
	p.is_epiphyte = false
	p.is_carpet = false

	# Dawn vs night via acclimation + penetration (soft-min f_light only).
	p._light_avg = 0.72
	var dawn: Dictionary = p._compute_growth_rate(1.0, 1.0, null)
	p._light_avg = 0.12
	var night: Dictionary = p._compute_growth_rate(1.0, 0.35, null)
	t.check(float(dawn.get("effective_rate", 0.0)) > float(night.get("effective_rate", 0.0)),
		"dawn effective_rate > night (got dawn=%.4f night=%.4f)" % [
			float(dawn.get("effective_rate", 0.0)), float(night.get("effective_rate", 0.0))])
	t.check(float(dawn.get("f_light", 0.0)) > float(night.get("f_light", 0.0)),
		"dawn f_light > night f_light")

	# Shade lives in f_light, not in polluted growth_nutrient.
	p._light_avg = 0.55
	p._shade_mult = Plant.SHADE_PENALTY
	var clean: Dictionary = p._compute_growth_rate(1.0, 1.0, null)
	var double_taxed: Dictionary = p._compute_growth_rate(Plant.SHADE_PENALTY, 1.0, null)
	t.check(float(clean.get("effective_rate", 0.0)) > float(double_taxed.get("effective_rate", 0.0)),
		"pre-softmin shade on growth_nutrient would double-tax (clean=%.4f taxed=%.4f)" % [
			float(clean.get("effective_rate", 0.0)),
			float(double_taxed.get("effective_rate", 0.0))])
	t.check(float(clean.get("f_light", 1.0)) < 0.95,
		"shade still limits via f_light (got %.3f)" % float(clean.get("f_light", 1.0)))
	t.check(is_equal_approx(float(clean.get("nutrient_mult", -1.0)), 1.0),
		"clean path keeps growth_nutrient=1 (diag nutrient_mult)")
	t.check(float(clean.get("f_nutrient", 0.0)) > float(double_taxed.get("f_nutrient", 1.0)),
		"double-taxed nutrient only hurts f_nutrient, proving shade must not enter it")

	# CO₂ is soft-min-only: low CO₂ drops f_co2 without needing a pre-mult.
	var sim := _Co2Stub.new()
	root.add_child(sim)
	p._shade_mult = 1.0
	p._light_avg = 0.6
	sim.co2 = 0.55
	var rich: Dictionary = p._compute_growth_rate(1.0, 1.0, sim)
	sim.co2 = 0.12
	var lean: Dictionary = p._compute_growth_rate(1.0, 1.0, sim)
	t.check(float(rich.get("f_co2", 0.0)) > float(lean.get("f_co2", 0.0)),
		"low CO₂ lowers f_co2 in soft-min")
	t.check(float(rich.get("effective_rate", 0.0)) > float(lean.get("effective_rate", 0.0)),
		"low CO₂ lowers rate via soft-min alone")
	t.check(is_equal_approx(float(rich.get("f_nutrient", 0.0)), float(lean.get("f_nutrient", 1.0))),
		"CO₂ must not leak into f_nutrient (no double CO₂ tax)")

	p.queue_free()
	sim.queue_free()
	print("SMOKE_PLANT_LIEBIG_CAUSE_B_OK")
	quit(t.finish())
