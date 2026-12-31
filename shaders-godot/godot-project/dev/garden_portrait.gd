# Render isolated production meshes for silhouette and attachment checks.
# Run with scripts/dev_run.sh --script res://dev/garden_portrait.gd
# and GARDEN_OUT=/absolute/directory. No World or active save is needed.
extends SceneTree

var viewport: SubViewport
var camera: Camera3D
var specimens: Node3D
var out: String


func _initialize() -> void:
	await process_frame
	seed(4729)
	var config := root.get_node("TankConfig")
	config.capture_mode = true
	VoxelMat.apply_global_palette(config)
	out = OS.get_environment("GARDEN_OUT")
	if out.is_empty():
		out = "user://garden"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	viewport = SubViewport.new()
	viewport.size = Vector2i(1056, 528)
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	viewport.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color8(29, 54, 60)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color8(198, 221, 236)
	env.ambient_light_energy = 0.7
	camera.environment = env
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -32, 0)
	light.shadow_enabled = true
	light.light_energy = 1.15
	viewport.add_child(light)
	specimens = Node3D.new()
	viewport.add_child(specimens)
	var ids := ["stone_lantern", "buddha_statue", "emerald_horse"]
	for i in ids.size():
		var sculpture := AquascapeObjectMeshes.spawn(ids[i])
		specimens.add_child(sculpture)
		sculpture.position.x = float(i - 1) * 1.27
		sculpture.rotation_degrees.y = -63.0 if i == 2 else 20.0
	await _shot("sculptures", Vector3(0, 0.78, 0), Vector3(0, 1.3, 6), 2.0)
	for node in specimens.get_children():
		node.free()
	ids = ["bronze_snail", "porcelain_crane", "lotus_lamp"]
	for i in ids.size():
		var ornament := AquascapeObjectMeshes.spawn(ids[i])
		specimens.add_child(ornament)
		ornament.position.x = float(i - 1) * 1.38
		ornament.rotation_degrees.y = -22.0
	await _shot("pond_trio", Vector3(0, 0.75, 0), Vector3(0, 1.9, 6), 2.12)
	for node in specimens.get_children():
		node.free()
	var morphs := ["frogbit", "red_root", "salvinia", "water_lettuce", "duckweed"]
	for i in morphs.size():
		var plant := FloatingPlant.new()
		specimens.add_child(plant)
		plant.position.x = float(i - 2) * 1.15
		plant.init_genome(FloaterGenome.enrich({"morph": morphs[i], "leaf_size": 0.28, "leaf_count": 5}))
	await _shot("floaters", Vector3(0, -0.25, 0), Vector3(0, 3.1, 5), 3.0)
	await _shot("roots", Vector3(0, -0.48, 0), Vector3(0, -1, 5), 3.0)
	for node in specimens.get_children():
		node.free()
	var flowers := ["frogbit", "water_hyacinth", "lily_pad"]
	for i in flowers.size():
		var plant := FloatingPlant.new()
		specimens.add_child(plant)
		plant.position.x = float(i - 1) * 1.06
		plant.init_genome({"morph": flowers[i], "leaf_size": 0.48, "leaf_count": 6,
			"flower_stage": FloatingPlant.FlowerStage.OPEN if i < 2 else FloatingPlant.FlowerStage.NONE})
	await _shot("blooms", Vector3(0, -0.07, 0), Vector3(0, 4.2, 4.7), 1.86)
	viewport.queue_free()
	await process_frame
	quit()


func _shot(label: String, target: Vector3, offset: Vector3, height: float) -> void:
	camera.size = height
	camera.position = target + offset
	camera.look_at(target)
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := out.path_join(label + ".png")
	var err := viewport.get_texture().get_image().save_png(path)
	if err != OK:
		push_error(error_string(err))
		quit(1)
	print("[garden] ", path)
