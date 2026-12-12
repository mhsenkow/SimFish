extends SceneTree

const ObjectMeshes := preload("res://scripts/aquascape_object_meshes.gd")

# Object tool: mesh spawn + click must not be stolen by hardscape drag.
func _initialize() -> void:
	await process_frame
	var w: Node3D = load("res://scripts/aquascape_test_stub.gd").new() as Node3D
	w.name = "SmokeObjectStub"
	root.add_child(w)
	var hs := Node3D.new()
	hs.name = "Hardscape"
	w.add_child(hs)

	var host := Node.new()
	host.set_script(load("res://scripts/aquascape_test_ui_host.gd"))
	root.add_child(host)

	var cam := Camera3D.new()
	cam.current = true
	root.add_child(cam)

	var palette := PanelContainer.new()
	root.add_child(palette)
	await process_frame

	var ctrl := AquascapeController.new()
	ctrl.setup(host, cam, w, palette)
	ctrl.is_active = true
	await process_frame

	ctrl.set_tool("object")
	ctrl.selected_object_id = "boulder"
	if ctrl.begin_drag(Vector2(400, 300)):
		push_error("[smoke_aquascape_objects] object tool must not begin hardscape drag")
		quit(1)
		return

	ctrl.set_tool("stone")
	if not ctrl.begin_drag(Vector2(400, 300)):
		pass  # ok — no hardscape to pick yet

	var fp: Vector3 = ObjectMeshes.footprint("castle", {"towers": 6, "height": 9})
	if fp.y < 1.0:
		push_error("[smoke_aquascape_objects] castle footprint height too small")
		quit(1)
		return

	var castle: Node3D = ObjectMeshes.spawn("castle", {"towers": 6, "height": 9})
	if castle.get_child_count() < 3:
		castle.free()
		push_error("[smoke_aquascape_objects] castle mesh too sparse")
		quit(1)
		return
	castle.free()

	var _ts := TestSupport.Suite.new("smoke_aquascape_objects")
	var all_objs: Array[Dictionary] = AquascapeObjectLibrary.all_objects()
	_ts.check(all_objs.size() >= 36, "library has at least 36 objects (%d)" % all_objs.size())
	_ts.check(AquascapeObjectLibrary.list_by_category("Hides").size() >= 8, "Hides category populated (%d)" % AquascapeObjectLibrary.list_by_category("Hides").size())
	for o in all_objs:
		var oid: String = String(o.get("id", ""))
		var vox: Array = AquascapeObjectLibrary.voxels_for(oid)
		_ts.check(not vox.is_empty(), "%s has voxels" % oid)
		var ofp: Vector3 = ObjectMeshes.footprint(oid)
		_ts.check(ofp.x > 0.1 and ofp.y > 0.05 and ofp.z > 0.1, "%s has valid footprint" % oid)
		var mesh_root: Node3D = ObjectMeshes.spawn(oid)
		_ts.check(mesh_root.get_child_count() >= 1, "%s spawns 3D mesh" % oid)
		mesh_root.free()

	# Verify upgraded Designer object grid, search filter, and 3D ghost preview.
	ctrl._object_category = "Hides"
	ctrl._refresh_object_buttons()
	_ts.check(ctrl._object_row.get_child_count() >= 8, "Hides filter populates named object tiles")
	var first_tile: Button = ctrl._object_row.get_child(0) as Button
	_ts.check(first_tile != null and first_tile.text.length() > 4, "object tile displays readable name")
	_ts.check(ctrl._object_info_label != null and not ctrl._object_info_label.text.is_empty(),
		"object info banner displays description")
	ctrl._object_category = "All"
	ctrl._object_search_text = "spiderwood"
	ctrl._refresh_object_buttons()
	_ts.check(ctrl._object_row.get_child_count() == 1, "search filter narrows to spiderwood")
	ctrl._object_search_text = ""
	ctrl.selected_object_id = "clay_pot"
	ctrl._ensure_object_ghost()
	_ts.check(ctrl._object_ghost != null and ctrl._object_ghost.get_child_count() >= 1,
		"3D hover ghost spawns for selected object")
	_ts.check(AquascapeObjectLibrary.is_hide_object("clay_pot"), "clay_pot registered as living hide")
	_ts.check(AquascapeObjectLibrary.is_hide_object("coconut_hut"), "coconut_hut registered as living hide")
	_ts.check(AquascapeObjectLibrary.is_bubbler_object("sponge_filter"), "sponge_filter registered as bubbler")

	# Verify round-trip persistence of yaw, scale, and starter_object edits.
	ctrl.object_yaw_deg = 135.0
	ctrl.object_scale_factor = 1.3
	ctrl._place_object_mesh(Vector3(1.2, 1.5, 0.4), "clay_pot", {}, false)
	var starter_mock := Node3D.new()
	starter_mock.set_meta("starter_object", true)
	starter_mock.set_meta("starter_object_idx", 0)
	starter_mock.set_meta("aquascape_object_id", "moss_ball")
	starter_mock.visible = false
	hs.add_child(starter_mock)
	var saved_arr: Array = ctrl.to_save_arr()
	for p_n in ctrl._placed:
		if is_instance_valid(p_n):
			p_n.free()
	ctrl._placed.clear()
	starter_mock.visible = true
	ctrl.restore_from_save(saved_arr)
	_ts.check(ctrl._placed.size() == 1, "library_object restored from save")
	if ctrl._placed.size() == 1:
		var restored: Node3D = ctrl._placed[0]
		_ts.approx(restored.rotation_degrees.y, 135.0, "restored object preserves yaw", 0.5)
		_ts.approx(restored.scale.x, 1.3, "restored object preserves scale", 0.02)
	_ts.check(not starter_mock.visible, "deleted starter_object stays hidden after restore")

	# Clean up SceneTree children before quitting so no RIDs leak.
	for c in root.get_children():
		c.free()

	print("[smoke] aquascape object meshes OK")
	quit(_ts.finish())