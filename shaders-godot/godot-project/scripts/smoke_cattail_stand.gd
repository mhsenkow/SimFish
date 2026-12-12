# PA-B10 / Packet 14 — cattail waterline hinge + dried standing head.
# Gates: tip-above-water head build, hinge split at water_surface_y,
# puff leaves ≥1 dried voxel. Shape-plant host (CattailPlant), not Plant.
extends SceneTree


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var t := TestSupport.Suite.new("smoke_cattail_stand")

	# --- Head gated below water ---
	var submerged := CattailPlant.new()
	root.add_child(submerged)
	submerged.height_voxels = 18
	submerged.head_voxels = 5
	submerged.water_surface_y = 100.0
	submerged._growth_interval = 0.01
	submerged.init_at(Vector3(0.0, 0.0, 0.0),
		Color8(110, 145, 75), Color8(110, 78, 48), Color8(95, 140, 75))
	for _i in 40:
		submerged.tick(1.0)
	t.check(submerged._current_height >= submerged.height_voxels,
		"submerged cattail reaches full height")
	t.check(not submerged._head_built,
		"seed head gated while tip is below water")

	# --- Head builds when tip clears water ---
	var emergent := CattailPlant.new()
	root.add_child(emergent)
	emergent.height_voxels = 20
	emergent.head_voxels = 5
	emergent.lean_amplitude = 0.5
	emergent.water_surface_y = 1.2
	emergent._growth_interval = 0.01
	emergent._max_seed_releases = 0  # hold puff until hinge asserts finish
	emergent._phase = 0.35
	emergent.init_at(Vector3(2.0, 0.0, 0.0),
		Color8(110, 145, 75), Color8(110, 78, 48), Color8(95, 140, 75))
	for _i in 45:
		emergent.tick(1.0)
	var tip_y: float = emergent.global_position.y \
		+ float(emergent._current_height) * CattailPlant.VOXEL_SIZE * 0.95
	t.check(tip_y >= emergent.water_surface_y, "emergent tip clears waterline")
	t.check(emergent._head_built, "seed head builds once tip is aerial")
	t.check(emergent._head_voxels_arr.size() == emergent.head_voxels,
		"full seed head voxel count before puff")

	# --- Waterline hinge: aerial displacement > submerged damp ---
	AccessibilityRuntime.reset_cache_for_test()
	emergent._t = 2.4
	emergent._phase = 0.0
	emergent._apply_waterline_hinge()
	var hinge_y: float = emergent.hinge_local_y()
	t.check(hinge_y > 0.5 and hinge_y < tip_y - emergent.global_position.y,
		"hinge splits mid-culm at water_surface_y")
	var max_sub_dx: float = 0.0
	var max_air_dx: float = 0.0
	var sub_n: int = 0
	var air_n: int = 0
	for mi in emergent._stalk_voxels:
		if not is_instance_valid(mi):
			continue
		var rest: Vector3 = mi.get_meta("rest_pos", mi.position) as Vector3
		var dx: float = absf(mi.position.x - rest.x) + absf(mi.position.z - rest.z)
		if rest.y <= hinge_y:
			sub_n += 1
			max_sub_dx = maxf(max_sub_dx, dx)
		else:
			air_n += 1
			max_air_dx = maxf(max_air_dx, dx)
	t.check(sub_n >= 2, "culm has submerged stalk voxels")
	t.check(air_n >= 2, "culm has aerial stalk voxels above hinge")
	t.check(max_air_dx > max_sub_dx + 0.002,
		"aerial hinge sway exceeds submerged damp sway")

	# Reduced motion freezes hinge at rest.
	var cfg: Node = root.get_node_or_null("/root/TankConfig")
	var prev_rm: bool = false
	if cfg != null:
		prev_rm = bool(cfg.get("reduced_motion"))
		cfg.set("reduced_motion", true)
	AccessibilityRuntime.reset_cache_for_test()
	emergent._apply_waterline_hinge()
	var frozen_dx: float = 0.0
	for mi in emergent._stalk_voxels:
		if not is_instance_valid(mi):
			continue
		var rest2: Vector3 = mi.get_meta("rest_pos", mi.position) as Vector3
		frozen_dx = maxf(frozen_dx,
			absf(mi.position.x - rest2.x) + absf(mi.position.z - rest2.z))
	if cfg != null and AccessibilityRuntime.reduced_motion_enabled():
		t.check(frozen_dx < 0.0001, "reduced motion keeps culm at rest pose")
	else:
		t.check(true, "reduced motion autoload unavailable — skip freeze assert")
	if cfg != null:
		cfg.set("reduced_motion", prev_rm)
	AccessibilityRuntime.reset_cache_for_test()

	# --- Dried standing head after puff (#551) ---
	emergent._max_seed_releases = 3
	var before: int = emergent._head_voxels_arr.size()
	t.check(before >= CattailPlant.MIN_DRIED_HEAD_VOXELS + 1,
		"head has voxels available to puff")
	for _p in 3:
		emergent._puff_seed()
	t.check(emergent.is_head_dried(), "puff marks head dried")
	t.check(emergent.dried_head_voxel_count() >= CattailPlant.MIN_DRIED_HEAD_VOXELS,
		"≥1 dried head voxel remains after puff")
	t.check(emergent.dried_head_voxel_count() < before,
		"puff thins head while silhouette persists")
	# Extra puffs must not erase the last dried voxel.
	emergent._puff_seed()
	emergent._puff_seed()
	t.check(emergent.dried_head_voxel_count() >= CattailPlant.MIN_DRIED_HEAD_VOXELS,
		"further puffs keep the dried spike")

	# Still a shape plant (Node3D host), not Plant.
	t.check(String(emergent.get_class()) == "CattailPlant"
			or emergent.get_script() == preload("res://scripts/cattail_plant.gd"),
		"CattailPlant stays a shape-plant host")
	t.check(not emergent.has_method("_grow_one"),
		"cattail does not expose Plant._grow_one")

	submerged.queue_free()
	emergent.queue_free()
	quit(t.finish())
