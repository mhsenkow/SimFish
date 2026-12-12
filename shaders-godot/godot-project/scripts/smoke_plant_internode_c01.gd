extends SceneTree

# PA-C01 / NATURALISM #3/#31 — heritable internode_len × light/etiolation.
# Pins I36.c acceptance: two clones differing only in internode_len show a
# measurable stem-Y spacing delta under identical light; etiolation still
# stretches; default gene 1.0 keeps legacy spacing.

const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_internode_c01")
	var host := Node3D.new()
	host.name = "InternodeC01Host"
	root.add_child(host)

	_check_heritable_spacing(t, host)
	_check_etiolation_still_stretches(t, host)
	_check_legacy_identity(t, host)
	_check_placement_mult(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	var merged: Dictionary = {
		"leaf_form": "lance",
		"max_height": 24,
		"asymmetry_seed": 1901,
		"sway_amplitude": 0.12,
	}
	merged.merge(params, true)
	p.water_surface_y = 50.0
	p.init(1, merged)
	return p


func _grow(p: Plant, n: int) -> void:
	for _i in n:
		if not p._grow_one():
			break


func _apex_y(p: Plant) -> float:
	if p.skeleton.node_count() <= 0:
		return 0.0
	return p.skeleton.apex_pos().y


func _check_heritable_spacing(t: TestSupport.Suite, host: Node3D) -> void:
	var compact: Plant = _make(host, {"internode_len": 0.7, "asymmetry_seed": 11})
	var wispy: Plant = _make(host, {"internode_len": 1.7, "asymmetry_seed": 11})
	compact._light_avg = 0.55
	wispy._light_avg = 0.55
	_grow(compact, 8)
	_grow(wispy, 8)
	t.equals(compact.current_height, wispy.current_height,
		"same node count under identical light")
	var dy: float = _apex_y(wispy) - _apex_y(compact)
	t.check(dy > Plant.VOXEL_SIZE * 0.35,
		"wispy internode_len stacks taller than compact (Δy=%.3f)" % dy)
	t.check(wispy._get_stem_top() > compact._get_stem_top(),
		"stem top follows heritable spacing")
	t.check(wispy._internode_extension_y > compact._internode_extension_y,
		"extension carries the gene delta")
	compact.free()
	wispy.free()


func _check_etiolation_still_stretches(t: TestSupport.Suite, host: Node3D) -> void:
	var dark: Plant = _make(host, {
		"internode_len": 1.0,
		"etiolation_sensitivity": 1.0,
		"asymmetry_seed": 22,
	})
	var lit: Plant = _make(host, {
		"internode_len": 1.0,
		"etiolation_sensitivity": 1.0,
		"asymmetry_seed": 22,
	})
	dark._light_avg = 0.05
	lit._light_avg = 0.90
	_grow(dark, 6)
	_grow(lit, 6)
	t.check(dark._internode_extension_y > lit._internode_extension_y + 1e-4,
		"low light still etiolates at gene=1 (dark=%.3f lit=%.3f)"
			% [dark._internode_extension_y, lit._internode_extension_y])
	t.check(_apex_y(dark) > _apex_y(lit),
		"etiolation is visible on skeleton apex Y")
	# Placement mult stretches under shade when sensitivity is on.
	dark._light_avg = 0.05
	lit._light_avg = 0.90
	t.check(dark._internode_placement_mult() > lit._internode_placement_mult(),
		"placement mult lengthens in shade")
	dark.free()
	lit.free()


func _check_legacy_identity(t: TestSupport.Suite, host: Node3D) -> void:
	var legacy: Plant = _make(host, {"asymmetry_seed": 33})
	t.check(is_equal_approx(legacy.internode_len, 1.0), "default internode_len is 1.0")
	t.check(is_equal_approx(legacy.etiolation_sensitivity, 0.0),
		"legacy etiolation_sensitivity is 0")
	legacy._light_avg = 0.05
	_grow(legacy, 5)
	t.check(is_equal_approx(legacy._internode_extension_y, 0.0),
		"legacy genomes keep exact spacing (extension stays 0)")
	t.check(is_equal_approx(legacy._internode_placement_mult(), 1.0),
		"legacy placement mult is identity")
	legacy.free()


func _check_placement_mult(t: TestSupport.Suite, host: Node3D) -> void:
	var p: Plant = _make(host, {
		"internode_len": 1.4,
		"etiolation_sensitivity": 0.0,
		"asymmetry_seed": 44,
	})
	t.check(is_equal_approx(p._internode_placement_mult(), 1.4),
		"placement mult equals gene when sensitivity is off")
	p.etiolation_sensitivity = 1.0
	p._light_avg = 0.05
	t.check(p._internode_placement_mult() > 1.4,
		"placement mult rises under shade when sensitivity is on")
	p._light_avg = 0.95
	t.check(p._internode_placement_mult() < 1.4,
		"placement mult shortens under bright light")
	p.free()
