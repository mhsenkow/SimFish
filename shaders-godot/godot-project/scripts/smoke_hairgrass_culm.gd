extends SceneTree

# A07.4 / implement swarm hairgrass culm — discrete terete culms at one crown.
# Culm count rises with height; legacy needle fan stays for non-hairgrass;
# carpet buried-stolon honesty (PA-B08) remains intact.

const PlantScript := preload("res://scripts/plant.gd")
const V: float = Plant.VOXEL_SIZE


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_hairgrass_culm")
	var host := Node3D.new()
	host.name = "HairgrassCulmHost"
	root.add_child(host)

	_check_template_culms(t)
	_check_crown_booking(t, host)
	_check_legacy_fan(t, host)
	_check_buried_stolon(t, host)

	host.queue_free()
	await process_frame
	quit(t.finish())


func _make(host: Node3D, params: Dictionary) -> Plant:
	var p: Plant = PlantScript.new()
	host.add_child(p)
	p.water_surface_y = 6.5
	var height: int = int(params.get("height", 0))
	var init_params: Dictionary = params.duplicate()
	init_params.erase("height")
	p.init(height, init_params)
	return p


func _check_template_culms(t: TestSupport.Suite) -> void:
	LeafShapes.reset_template_cache()
	var single: Array = LeafShapes.get_leaf_template("needle", {
		"length": 5, "culms": 1,
	})
	var fan: Array = LeafShapes.get_leaf_template("needle", {
		"length": 5, "culms": 7,
	})
	t.check(single.size() >= 2 and single.size() <= 7,
		"single culm is a short terete stem (%d voxels)" % single.size())
	t.check(fan.size() > single.size() * 3,
		"legacy fan has many more voxels than one culm (%d vs %d)"
			% [fan.size(), single.size()])
	var again: Array = LeafShapes.get_leaf_template("needle", {
		"length": 5, "culms": 1,
	})
	t.check(single == again, "culm=1 template cache hits")


func _check_crown_booking(t: TestSupport.Suite, host: Node3D) -> void:
	var hair: Plant = _make(host, {
		"species_id": "dwarf_hairgrass",
		"leaf_form": "needle",
		"is_carpet": true,
		"stolon_habit": "buried",
		"max_height": 3,
		"leaf_length": 5,
		"co2_demand": 0.4,
		"sway_amplitude": 0.42,
		"asymmetry_seed": 91,
		"height": 0,
	})
	t.check(hair._uses_hairgrass_culms(), "dwarf_hairgrass uses culm crown path")
	t.check(not hair._carpet_creep_species(),
		"hairgrass stays out of MC/HC/glosso creep guild")

	var culms_h1: int = Plant.hairgrass_culm_count(1)
	var culms_h3: int = Plant.hairgrass_culm_count(3)
	t.check(culms_h1 >= 3, "seedling opens a small culm tuft (%d)" % culms_h1)
	t.check(culms_h3 > culms_h1,
		"culm count rises with height (%d → %d)" % [culms_h1, culms_h3])

	hair._grow_one()
	var after_1: int = _hg_culm_count(hair)
	t.check(after_1 == culms_h1,
		"first grow books seedling culms (got %d want %d)" % [after_1, culms_h1])
	t.check(_mean_group_voxels(hair) <= 8.0,
		"each leaf group is one culm, not a 7-blade fan (mean %.1f voxels)"
			% _mean_group_voxels(hair))

	hair._grow_one()
	hair._grow_one()
	var after_3: int = _hg_culm_count(hair)
	t.check(after_3 == culms_h3,
		"height 3 books mature culm count (got %d want %d)" % [after_3, culms_h3])
	t.check(after_3 > after_1,
		"more culms after further growth (%d → %d)" % [after_1, after_3])

	# Crown stays near substrate (lawn), not a stacked column of fans.
	var mean_y: float = _mean_leaf_y(hair)
	t.check(mean_y < V * 4.5,
		"culm lawn stays low (mean y=%.3f)" % mean_y)
	hair.queue_free()


func _check_legacy_fan(t: TestSupport.Suite, host: Node3D) -> void:
	# Generic needle (not hairgrass/eleocharis) keeps the decorative fan.
	var other: Plant = _make(host, {
		"species_id": "eriocaulon_vietnam",
		"leaf_form": "needle",
		"is_carpet": false,
		"max_height": 4,
		"leaf_length": 5,
		"asymmetry_seed": 12,
		"height": 0,
	})
	t.check(not other._uses_hairgrass_culms(),
		"non-hairgrass needle skips the culm crown path")
	other._grow_one()
	t.check(other._leaf_groups.size() == 1,
		"legacy needle grows one fan event per step")
	t.check(_mean_group_voxels(other) > 8.0,
		"legacy needle keeps multi-blade fan silhouette (mean %.1f)"
			% _mean_group_voxels(other))
	other.queue_free()


func _check_buried_stolon(t: TestSupport.Suite, host: Node3D) -> void:
	var hair: Plant = _make(host, {
		"species_id": "dwarf_hairgrass",
		"leaf_form": "needle",
		"is_carpet": true,
		"stolon_habit": "buried",
		"max_height": 3,
		"leaf_length": 5,
		"asymmetry_seed": 44,
		"height": 2,
	})
	t.check(hair._stolon_is_buried(), "hairgrass stolons stay buried (PA-B08)")
	t.check(hair._carpet_stolon_runner_species(),
		"VT #273 peer lattice still includes hairgrass")
	hair._begin_runner()
	t.check(hair._runner_origin.y < -V * 0.25,
		"runner origin under crown (y=%.3f)" % hair._runner_origin.y)
	hair.queue_free()


func _hg_culm_count(p: Plant) -> int:
	var n: int = 0
	for st in p._leaf_states:
		if (st as Dictionary).has("hg_culm"):
			n += 1
	return n


func _mean_group_voxels(p: Plant) -> float:
	if p._leaf_groups.is_empty():
		return 0.0
	var sum: float = 0.0
	for grp in p._leaf_groups:
		sum += float((grp as Array).size())
	return sum / float(p._leaf_groups.size())


func _mean_leaf_y(p: Plant) -> float:
	var sum: float = 0.0
	var n: int = 0
	for grp in p._leaf_groups:
		if not (grp is Array):
			continue
		for h in grp:
			if h is VoxelBatch.Handle:
				sum += (h as VoxelBatch.Handle).transform.origin.y
				n += 1
	if n == 0:
		return 0.0
	return sum / float(n)
