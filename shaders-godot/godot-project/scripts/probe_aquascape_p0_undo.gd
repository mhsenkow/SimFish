extends SceneTree

# Tiny P0 probe for aquascape eraser undo / tank place / hardscape redo.
# Not a smoke_* (would be auto-executed by run_smokes.sh).
func _initialize() -> void:
	await process_frame
	var w: Node3D = load("res://scripts/aquascape_test_stub.gd").new() as Node3D
	root.add_child(w)
	var hs := Node3D.new()
	hs.name = "Hardscape"
	w.add_child(hs)
	var host := Node.new()
	host.set_script(load("res://scripts/aquascape_test_ui_host.gd"))
	root.add_child(host)
	var cam := Camera3D.new()
	root.add_child(cam)
	var palette := PanelContainer.new()
	root.add_child(palette)
	await process_frame

	var ctrl := AquascapeController.new()
	ctrl.setup(host, cam, w, palette)
	ctrl.is_active = true

	var g := Vector3i(2, 4, 2)
	var c := Color(0.55, 0.82, 0.95)
	ctrl._build_grid.place_cell(g, c, "glass")
	ctrl._push_build_remove_undo(ctrl._build_grid.remove_cell(g))
	ctrl.undo()
	var erase_ok: bool = ctrl._build_grid.has_cell(g) and not ctrl._build_grid.has_cell(Vector3i.ZERO)

	var n0: int = ctrl._placed.size()
	ctrl._place_object_mesh(Vector3(20.0, 1.5, 20.0), "clay_pot", {}, true)
	var blocked: bool = ctrl._placed.size() == n0
	ctrl._place_object_mesh(Vector3(0.4, 1.5, 0.2), "clay_pot", {}, true)
	var piece: Node3D = ctrl._placed.back() as Node3D
	ctrl.undo()
	var undo_hide: bool = is_instance_valid(piece) and not piece.visible
	ctrl.redo()
	var redo_show: bool = is_instance_valid(piece) and piece.visible and ctrl._placed.has(piece)

	print("PROBE erase_undo_ok=%s tank_block_ok=%s hardscape_redo_ok=%s" % [
		erase_ok, blocked, undo_hide and redo_show,
	])
	quit(0 if (erase_ok and blocked and undo_hide and redo_show) else 1)
