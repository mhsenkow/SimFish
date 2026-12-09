extends SceneTree

# VISUAL_TRUTH_500 #325 — invert voxel forms: parts present + sane mesh budgets.

const SnailScript := preload("res://scripts/snail.gd")
const ShrimpScript := preload("res://scripts/shrimp.gd")
const MicrofaunaSwarmScript := preload("res://scripts/microfauna_swarm.gd")

const MIN_VOXELS: int = 3
const MAX_SHRIMP_VOXELS: int = 220
const MAX_SNAIL_MESHES: int = 96
const MAX_CLAM_MESHES: int = 28
const MIN_WORM_SEGMENTS: int = 5
const MIN_WORM_BRISTLES: int = 10
const MAX_WORM_MESHES: int = 90


func _initialize() -> void:
	await process_frame
	var t := TestSupport.Suite.new("smoke_invert_form")
	var host := Node3D.new()
	host.name = "InvertFormHost"
	root.add_child(host)

	var shrimp_genomes: Array[Dictionary] = [
		{"species": "shrimp", "body_shape": "caridean", "lifespan_v": 99},
		{"species": "shrimp", "body_shape": "crab", "claw_size": 0.8, "lifespan_v": 99},
		{"species": "shrimp", "body_shape": "caridean", "filter_fans": true, "lifespan_v": 99},
	]
	for gi in shrimp_genomes.size():
		var g: Dictionary = shrimp_genomes[gi]
		var shrimp: Shrimp = ShrimpScript.new()
		shrimp.name = "ShrimpForm_%d" % gi
		host.add_child(shrimp)
		shrimp.init_genome(g)
		var voxels: int = shrimp._voxel_builder.handles.size() if shrimp._voxel_builder != null else 0
		t.check(voxels >= MIN_VOXELS, "shrimp variant %d has voxels (%d)" % [gi, voxels])
		t.check(voxels <= MAX_SHRIMP_VOXELS,
			"shrimp variant %d within budget (%d)" % [gi, voxels])
		shrimp.queue_free()

	var world_script: GDScript = load("res://scripts/world.gd") as GDScript
	var builder: Node = world_script.new()
	var snail_shapes: Array[String] = ["turbo", "apple", "ramshorn"]
	for si in snail_shapes.size():
		var shape: String = snail_shapes[si]
		var snail: SnailScript = SnailScript.new()
		snail.name = "SnailForm_%s" % shape
		snail.shell_shape = shape
		snail.shell_size = 1.1 if shape == "apple" else 1.0
		snail.wall_normal = Vector3.BACK
		host.add_child(snail)
		builder.call("_build_snail_body", snail)
		snail.bind_body()
		var meshes: int = _count_meshes(snail)
		t.check(meshes >= MIN_VOXELS, "%s snail has body meshes (%d)" % [shape, meshes])
		t.check(meshes <= MAX_SNAIL_MESHES,
			"%s snail within mesh budget (%d)" % [shape, meshes])
		if shape == "apple":
			t.check(snail._foot_ruffle.size() >= 6, "apple snail foot ruffle (#311)")
			snail._tuck = 0.7
			snail._tick_operculum(0.2)
			t.check(snail._operculum_pivot != null, "apple snail operculum pivot (#313)")
			t.check(snail._operculum_ext > 0.2, "retracted apple shows operculum")
		snail.queue_free()
	builder.free()

	var clam := Clam.new()
	clam.name = "ClamForm"
	host.add_child(clam)
	clam.init_genome({"shell_size": 1.0})
	var clam_meshes: int = _count_meshes(clam)
	t.check(clam_meshes >= MIN_VOXELS, "clam has shell/mantle meshes (%d)" % clam_meshes)
	t.check(clam_meshes <= MAX_CLAM_MESHES, "clam within mesh budget (%d)" % clam_meshes)
	clam.queue_free()

	var worm := BristleWorm.new()
	worm.name = "BristleWormForm"
	worm.substrate_top_y = 1.6
	host.add_child(worm)
	t.check(worm._segments.size() >= MIN_WORM_SEGMENTS,
		"bristle worm segments (%d)" % worm._segments.size())
	t.check(worm._bristles.size() >= MIN_WORM_BRISTLES,
		"bristle worm parapodia picks (%d)" % worm._bristles.size())
	var worm_meshes: int = _count_meshes(worm)
	t.check(worm_meshes >= MIN_WORM_SEGMENTS + MIN_WORM_BRISTLES,
		"bristle worm mesh count (%d)" % worm_meshes)
	t.check(worm_meshes <= MAX_WORM_MESHES,
		"bristle worm within mesh budget (%d)" % worm_meshes)
	worm.queue_free()

	var swarm_proto: Node3D = MicrofaunaSwarmScript.new()
	for morph in MicrofaunaSwarmScript.MORPHS:
		var baked: ArrayMesh = swarm_proto._bake_morph_mesh(morph)
		t.check(baked.get_surface_count() > 0,
			"microfauna morph %d bakes geometry" % morph)
	swarm_proto.free()

	var swarm: Node3D = MicrofaunaSwarmScript.new()
	swarm.name = "MicrofaunaForm"
	host.add_child(swarm)
	await process_frame
	var mmi: Array = swarm._mmi
	t.check(mmi.size() == MicrofaunaSwarmScript.MORPHS,
		"microfauna swarm morph slots (%d)" % mmi.size())
	for mi in mmi:
		var inst: MultiMeshInstance3D = mi as MultiMeshInstance3D
		t.check(inst != null and inst.multimesh != null
			and inst.multimesh.mesh != null, "microfauna multimesh mesh present")
	swarm.queue_free()

	host.queue_free()
	quit(t.finish())


func _count_meshes(n: Node) -> int:
	var total: int = 0
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			total += 1
	for child in n.get_children():
		total += _count_meshes(child)
	return total