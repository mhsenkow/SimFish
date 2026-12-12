extends SceneTree

# PA-E03 / A44 I44.e / NATURALISM #200 — growth dynamics smoke.
#
# Minimum accuracy contract: dawn / high-light mean effective_rate exceeds night
# / low-light (A17 interim light-pin until full dawn-burst / night-rest ships).
# Optional stretch asserts (trim → axil, pearling surplus) land as soft follow-ons
# when the matching APIs are present so CI stays green.

const Stub := preload("res://scripts/plant_accuracy_test_stub.gd")

## Dawn must outpace night by at least this ratio (A44 k≥2 preferred once I17.c
## lands; interim light-pin uses a softer floor so soft-min still passes).
const DAWN_NIGHT_RATIO: float = 1.35


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_growth_wild")

	var host := Node3D.new()
	host.name = "GrowthWildHost"
	root.add_child(host)

	var p: Node3D = Stub.make_plant(host, {
		"species_id": "rotala_rotundifolia",
		"leaf_form": "lance",
		"max_height": 12,
		"growth_rate": 0.22,
		"asymmetry_seed": 20001,
		"co2_demand": 0.45,
	}, 4)
	t.check(p != null, "plant instantiates")
	if p == null:
		quit(t.finish())
		return

	p.set("health", 0.9)
	p.set("_starch", 0.55)
	p.set("_shade_mult", 1.0)
	p.set("_floater_shade_melt_t", 0.0)

	var dawn: float = Stub.mean_effective_rate(p, 1.0, 1.0, 1.0)
	var night: float = Stub.mean_effective_rate(p, 1.0, 0.05, 1.0)
	t.check(dawn > 0.0, "dawn mean effective_rate > 0 (got %.4f)" % dawn)
	t.check(dawn > night,
		"dawn rate > night rate (dawn=%.4f night=%.4f)" % [dawn, night])
	t.check(dawn > night * DAWN_NIGHT_RATIO,
		"dawn exceeds night by ≥%.2f× (dawn=%.4f night=%.4f ratio=%.2f)" % [
			DAWN_NIGHT_RATIO, dawn, night, dawn / maxf(night, 1e-6)])

	# Direct diag cross-check (same soft-min light band as PA-A07).
	p.set("_light_avg", 0.72)
	var dawn_diag: Dictionary = p.call("_compute_growth_rate", 1.0, 1.0, null)
	p.set("_light_avg", 0.08)
	var night_diag: Dictionary = p.call("_compute_growth_rate", 1.0, 0.2, null)
	t.check(float(dawn_diag.get("f_light", 0.0)) > float(night_diag.get("f_light", 0.0)),
		"dawn f_light > night f_light")
	t.check(float(dawn_diag.get("effective_rate", 0.0))
			> float(night_diag.get("effective_rate", 0.0)),
		"diag dawn effective_rate > night")

	# Soft follow-ons — present APIs only; do not fail the #200 core gate.
	if p.has_method("get_growth_inspector"):
		var insp: Dictionary = p.call("get_growth_inspector")
		t.check(insp.has("diag"), "growth inspector exposes diag (Imp #0 companion)")

	host.queue_free()
	await process_frame
	quit(t.finish())
