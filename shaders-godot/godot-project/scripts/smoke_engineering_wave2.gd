extends SceneTree

# Regression smoke for Engineering Pass Wave 2 (Items 09-16):
# - Item 09: MindBoidsCompute.reset_for_test()/shutdown() frees local RenderingDevice
# - Item 10: VoxelMat bounded caches + shutdown() clears all static refs
# - Item 11: Static caches teardown on MindBoidsBuffer, Plant, FloatingPlant, BakedCaustics, UiNavIcons
# - Item 12: World._exit_tree() disconnects AIDirector.chronicle_line
# - Item 13: LibraryPanel._exit_tree() disconnects viewport size_changed & SpeciesLibrary.library_changed
# - Item 14: TankFlowField.flush() joins in-flight worker task
# - Item 15: GuardianLlm reaps finished zombie threads & joins on shutdown
# - Item 16: MindBrainPool thread-local in_worker() + shutdown_join() clears _owners & _snap_banks

const _UiNavIcons := preload("res://scripts/ui_nav_icons.gd")


func _initialize() -> void:
	var s := TestSupport.Suite.new("smoke_engineering_wave2")

	# Item 09: MindBoidsCompute.shutdown() clears state cleanly
	MindBoidsCompute.shutdown()
	s.check(MindBoidsCompute._rd == null, "MindBoidsCompute.shutdown leaves _rd null")
	s.check(not MindBoidsCompute._gpu_ready, "MindBoidsCompute.shutdown resets _gpu_ready")

	# Item 10: VoxelMat caches are bounded and shutdown() clears all static refs
	var dummy_cache: Dictionary = {}
	for i in range(600):
		VoxelMat._cache_put_bounded(dummy_cache, i, i, 128)
	s.check(dummy_cache.size() <= 128, "VoxelMat._cache_put_bounded caps dictionary size")
	var _bm: BoxMesh = VoxelMat.get_box(Vector3(0.25, 0.25, 0.25))
	s.check(_bm != null and VoxelMat._mesh_cache.size() >= 1, "VoxelMat populates _mesh_cache")
	VoxelMat.shutdown()
	s.check(VoxelMat._mesh_cache.is_empty(), "VoxelMat.shutdown clears _mesh_cache")
	s.check(VoxelMat._mat_cache.is_empty(), "VoxelMat.shutdown clears _mat_cache")
	s.check(VoxelMat._room_mat_cache.is_empty(), "VoxelMat.shutdown clears _room_mat_cache")
	s.check(VoxelMat._sub_opaque_mat_cache.is_empty(), "VoxelMat.shutdown clears _sub_opaque_mat_cache")
	s.check(VoxelMat._sub_caustic_mat_cache.is_empty(), "VoxelMat.shutdown clears _sub_caustic_mat_cache")
	s.check(VoxelMat._flower_foliage_cache.is_empty(), "VoxelMat.shutdown clears _flower_foliage_cache")
	s.check(VoxelMat._trans_cache.is_empty(), "VoxelMat.shutdown clears _trans_cache")
	s.check(VoxelMat._mouthbrood_cache.is_empty(), "VoxelMat.shutdown clears _mouthbrood_cache")
	s.check(VoxelMat._palette_cfg_pending == null, "VoxelMat.shutdown clears _palette_cfg_pending")

	# Item 11: Static cache teardown hooks exist and clear cleanly
	var tmp_node := Node.new()
	MindBoidsBuffer.fish_refs.append(tmp_node)
	MindBoidsBuffer._fish_index[999] = 0
	MindBoidsBuffer.reset_for_test()
	s.check(MindBoidsBuffer.fish_refs.is_empty(), "MindBoidsBuffer.reset_for_test clears fish_refs")
	s.check(MindBoidsBuffer._fish_index.is_empty(), "MindBoidsBuffer.reset_for_test clears _fish_index")
	tmp_node.free()
	Plant.shutdown_static_caches()
	s.check(Plant._shared_pearling_material == null, "Plant.shutdown_static_caches clears material")
	FloatingPlant.shutdown_static_caches()
	s.check(FloatingPlant._morph_shell_cache.is_empty(), "FloatingPlant.shutdown_static_caches clears cache")
	BakedCaustics.reset_for_test()
	s.check(BakedCaustics._tex == null, "BakedCaustics.reset_for_test clears _tex")
	var _ic: Texture2D = _UiNavIcons.texture("create")
	s.check(_ic != null, "UiNavIcons renders icon")
	_UiNavIcons.shutdown_static_caches()
	s.check(_UiNavIcons._cache.is_empty(), "UiNavIcons.shutdown_static_caches clears _cache")

	# Item 12 & 13: Named handlers + _exit_tree exist on World & LibraryPanel
	var world_script: GDScript = load("res://scripts/world.gd") as GDScript
	var world_methods: Array = world_script.get_script_method_list().map(func(m: Dictionary) -> String: return String(m.get("name", "")))
	s.check(world_methods.has("_on_ai_chronicle_line"), "World defines named _on_ai_chronicle_line")
	s.check(world_methods.has("_exit_tree"), "World defines _exit_tree")
	var lib_script: GDScript = load("res://scripts/library_panel.gd") as GDScript
	var lib_methods: Array = lib_script.get_script_method_list().map(func(m: Dictionary) -> String: return String(m.get("name", "")))
	s.check(lib_methods.has("_on_viewport_size_changed"), "LibraryPanel defines named _on_viewport_size_changed")
	s.check(lib_methods.has("_exit_tree"), "LibraryPanel defines _exit_tree")

	# Item 14: TankFlowField.flush() joins safely
	var ff := TankFlowField.new()
	ff.flush()
	s.check(ff._task_id == -1, "TankFlowField.flush leaves _task_id == -1")

	# Item 15: GuardianLlm _reap_zombie_threads + _shutdown_threads join cleanly
	var g_script: GDScript = load("res://scripts/guardian_llm.gd") as GDScript
	var g: Node = g_script.new()
	var zt := Thread.new()
	zt.start(func() -> void: pass)
	while zt.is_alive():
		OS.delay_msec(1)
	g._zombie_threads.append(zt)
	g._reap_zombie_threads()
	s.check(g._zombie_threads.is_empty(), "GuardianLlm._reap_zombie_threads reaps finished threads")
	g._shutdown_threads()
	g.free()

	# Item 16: MindBrainPool thread-local in_worker() + shutdown_join() clears _owners & _snap_banks
	MindBrainPool.reset_for_test()
	s.check(not MindBrainPool.in_worker(), "MindBrainPool.in_worker() false on main thread")
	MindBrainPool._owners["f1"] = 12345
	MindBrainPool._snap_banks[0]["k"] = 1
	MindBrainPool.shutdown_join()
	s.check(MindBrainPool._owners.is_empty(), "MindBrainPool.shutdown_join clears _owners")
	s.check((MindBrainPool._snap_banks[0] as Dictionary).is_empty(), "MindBrainPool.shutdown_join clears _snap_banks")

	quit(s.finish())
