extends SceneTree

# PA-B06 / A27 / A47 — arched describe_runner, batched mesh, clone-edge clear.


const PlantScript := preload("res://scripts/plant.gd")


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_plant_stolon_runner")

	# ---- LeafShapes.describe_runner is arched + non-flat --------------------
	var descs: Array = LeafShapes.describe_runner(
		Vector3.ZERO, Vector3(2.0, 0.0, 0.0), Color(0.25, 0.45, 0.22), true)
	t.check(descs.size() >= 3, "describe_runner yields segments")
	var max_arch: float = 0.0
	var tip_count: int = 0
	for d in descs:
		max_arch = maxf(max_arch, absf(float(d.get("arch_y", 0.0))))
		if bool(d.get("is_tip", false)):
			tip_count += 1
	t.check(max_arch > 0.01, "runner arch_y is non-flat (NATURALISM #24)")
	t.check(tip_count == 2, "runner includes two tip leaves")

	# build_runner still returns MeshInstance3D templates for inspect paths
	var nodes: Array = LeafShapes.build_runner(
		Vector3.ZERO, Vector3(1.5, 0.0, 0.0), Color(0.2, 0.4, 0.2))
	t.check(nodes.size() >= 3, "build_runner wraps descriptors")
	for n in nodes:
		if n is Node:
			(n as Node).free()

	# ---- Plant advances into VoxelBatch, not MeshInstance3D children --------
	var host := Node3D.new()
	root.add_child(host)

	var parent: Plant = PlantScript.new() as Plant
	host.add_child(parent)
	parent.init(4, {
		"leaf_form": "ribbon",
		"max_height": 16,
		"asymmetry_seed": 42,
		"species_id": "vallisneria_nana",
		"stolon_habit": "surface",
	})
	parent._runner_origin = Vector3(0.0, 0.04, 0.0)
	parent._runner_target = Vector3(1.8, 0.04, 0.0)
	parent._runner_active = true
	parent._runner_progress = 0.0
	parent._runner_handles.clear()
	parent._prepare_runner_descriptors(true)
	t.check(parent._runner_segment_descs.size() >= 2, "prepared arched segment descs")

	# Drive one full episode without a World spawn (no sim) — mesh path only.
	for _i in 20:
		parent._advance_runner(Plant.RUNNER_SEGMENT_TIME)
		if not parent._runner_active:
			break
	t.check(not parent._runner_active, "runner episode completed")
	t.check(parent._runner_batch != null, "runner uses VoxelBatch")
	t.check(parent._runner_handles.size() >= 2, "batched handles placed")
	var mesh_kids: int = 0
	for c in parent.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("RunnerBody"):
			mesh_kids += 1
	t.check(mesh_kids == 0, "no long-lived RunnerBody MeshInstance3D (A47)")

	# ---- Clone edge register + clear on unregister/death --------------------
	var reg := PlantLineageRegistry.new()
	var daughter: Plant = PlantScript.new() as Plant
	host.add_child(daughter)
	daughter.init(1, {
		"leaf_form": "ribbon",
		"max_height": 8,
		"asymmetry_seed": 99,
		"species_id": "vallisneria_nana",
	})
	reg.register_genome(PlantGenome.from_plant(parent), parent.get_instance_id())
	reg.register_genome(PlantGenome.from_plant(daughter), daughter.get_instance_id())
	reg.register_clone_edge(parent.get_instance_id(), daughter.get_instance_id())
	t.equals(reg.clone_daughters_of(parent.get_instance_id()).size(), 1,
		"parent→daughter clone edge registered")
	t.equals(reg.clone_parent_of(daughter.get_instance_id()), parent.get_instance_id(),
		"daughter points at parent")
	reg.unregister_plant(parent.get_instance_id())
	t.equals(reg.clone_daughters_of(parent.get_instance_id()).size(), 0,
		"clone edges cleared on unregister/death")
	t.equals(reg.clone_parent_of(daughter.get_instance_id()), 0,
		"daughter edge cleared with parent death")

	host.queue_free()
	quit(t.finish())
